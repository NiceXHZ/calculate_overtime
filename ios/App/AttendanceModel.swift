import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class AttendanceModel {
    private(set) var log = AttendanceLog()
    private(set) var holidays: [String: Bool] = [:]
    private(set) var loaded = false
    private(set) var working = false
    private(set) var feedbackID = 0
    private(set) var feedback: SensoryFeedback = .success
    private(set) var undoTime: Date?
    var notice: String?
    var error: String?

    private var holidayYears: Set<String> = []
    private var loadGeneration = 0

    func reload() async {
        guard !working else { return }
        await readSnapshot()
    }

    private func readSnapshot() async {
        loadGeneration += 1
        let generation = loadGeneration
        do {
            let snapshot = try await Task.detached { try SharedAttendance.store(requireGroup: false).load() }.value
            guard generation == loadGeneration else { return }
            log = snapshot
            loaded = true
        } catch {
            guard generation == loadGeneration else { return }
            self.error = error.localizedDescription
        }
    }

    func clockIn() async {
        let now = Date.now
        await change {
            let didClockIn = try SharedAttendance.clockIn(at: now, requireGroup: false)
            return didClockIn ? WorkTime.date(WorkTime.milliseconds(now)) : nil
        } apply: { time in
            undoTime = time
            report(time.map { "已打卡 · \(WorkTime.time($0))" } ?? "刚刚已经打卡",
                   feedback: time == nil ? .warning : .success)
        }
    }

    func add(_ date: Date) async {
        await change {
            try SharedAttendance.store(requireGroup: false).add(date)
            SharedAttendance.refreshWidgets()
        } apply: { _ in
            undoTime = nil
            report("已补录 · \(WorkTime.time(date))", feedback: .success)
        }
    }

    func remove(_ date: Date) async {
        await change(refresh: false) {
            let result = try SharedAttendance.store(requireGroup: false).remove(date)
            if result.changed { SharedAttendance.refreshWidgets() }
            return result
        } apply: { result in
            log = result.log
            undoTime = nil
            report(result.changed ? "已删除打卡" : "这笔打卡已不存在",
                   feedback: result.changed ? .success : .warning)
        }
    }

    func importBackup(_ url: URL) async {
        await change {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let attributes = try url.resourceValues(forKeys: [.fileSizeKey])
            guard (attributes.fileSize ?? 0) <= AttendanceLog.maxBytes else { throw AttendanceError.tooLarge }
            try SharedAttendance.store(requireGroup: false).merge(Data(contentsOf: url))
            SharedAttendance.refreshWidgets()
        } apply: { _ in
            undoTime = nil
            report("已合并打卡记录", feedback: .success)
        }
    }

    func loadHolidays(for year: String) async {
        guard holidayYears.insert(year).inserted else { return }
        let overrides = await Task.detached { HolidayData.bundledOrCached(year: year) }.value
        holidays.merge(overrides) { _, updated in updated }
        if let updated = await Task.detached(operation: { await HolidayData.refresh(year: year) }).value {
            holidays.merge(updated) { _, refreshed in refreshed }
        }
    }

    private func change<Result: Sendable>(
        refresh: Bool = true,
        _ operation: @escaping @Sendable () throws -> Result,
        apply: (Result) -> Void
    ) async {
        guard !working else { return }
        working = true
        loadGeneration += 1
        defer { working = false }
        do {
            let result = try await Task.detached(operation: operation).value
            if refresh { await readSnapshot() }
            apply(result)
        } catch {
            self.error = error.localizedDescription
            feedback = .error
            feedbackID += 1
        }
    }

    private func report(_ message: String, feedback: SensoryFeedback) {
        self.feedback = feedback
        notice = message
        feedbackID += 1
        AccessibilityNotification.Announcement(message).post()
    }
}

private struct HolidayData: Decodable {
    struct Day: Decodable {
        let date: String
        let isOffDay: Bool
    }

    let year: Int
    let days: [Day]

    static func bundledOrCached(year: String) -> [String: Bool] {
        for url in [cacheURL(year), Bundle.main.url(forResource: "holidays-\(year)", withExtension: "json")] {
            if let url, let data = try? Data(contentsOf: url), let decoded = decode(data, year: year) {
                return decoded
            }
        }
        return [:]
    }

    static func refresh(year: String) async -> [String: Bool]? {
        guard let path = cacheURL(year),
              let url = URL(string: "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json") else { return nil }
        let values = try? path.resourceValues(forKeys: [.contentModificationDateKey])
        if let modified = values?.contentModificationDate, Date.now.timeIntervalSince(modified) < 7 * 86_400 {
            return nil
        }
        do {
            let request = URLRequest(url: url, timeoutInterval: 10)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let decoded = decode(data, year: year) else { return nil }
            try? FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: path, options: .atomic)
            return decoded
        } catch { return nil }
    }

    private static func decode(_ data: Data, year: String) -> [String: Bool]? {
        guard let result = try? JSONDecoder().decode(Self.self, from: data), String(result.year) == year else { return nil }
        return Dictionary(result.days.filter { WorkTime.start($0.date) != nil }.map { ($0.date, $0.isOffDay) },
                          uniquingKeysWith: { _, last in last })
    }

    private static func cacheURL(_ year: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Holidays", isDirectory: true)
            .appendingPathComponent("\(year).json")
    }
}

struct AttendanceDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    let bytes: Data

    init(_ bytes: Data) { self.bytes = bytes }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw AttendanceError.invalidBackup }
        self.bytes = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}
