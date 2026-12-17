import Foundation
import CoreFoundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class AttendanceModel {
    private struct Snapshot: Sendable {
        let log: AttendanceLog
        let history: AttendanceHistory

        init(log: AttendanceLog) {
            self.log = log
            history = AttendanceHistory(log: log)
        }

        static func updated(log: AttendanceLog, previous: AttendanceLog) -> Self? {
            guard log != previous else { return nil }
            return Self(log: log)
        }
    }

    private struct PendingUndo: Equatable {
        let time: Date
        let deadline: ContinuousClock.Instant
    }

    private var snapshot = Snapshot(log: AttendanceLog())
    var log: AttendanceLog { snapshot.log }
    var history: AttendanceHistory { snapshot.history }

    private(set) var holidays: [String: Bool] = [:]
    private(set) var loaded = false
    private(set) var working = false
    private(set) var feedbackID = 0
    private(set) var feedback: SensoryFeedback = .success
    private(set) var noticeID = 0

    private let undoClock = ContinuousClock()
    private var pendingUndo: PendingUndo?
    var undoTime: Date? { pendingUndo?.time }
    var notice: String?
    var error: String?

    private(set) var settledYears: Set<Int> = []
    private(set) var route: StorageRoute = .local
    private(set) var migrationFailed = false
    private var reloadPending = false
    // One process-wide observer. No view or model pointer crosses the C callback boundary.
    static let recordsChanged = Notification.Name(SharedAttendance.changeName)
    private static let observeRecords: Void = {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: AttendanceModel.recordsChanged, object: nil)
            }
        }, SharedAttendance.changeName as CFString, nil, .deliverImmediately)
    }()

    init() {
        _ = Self.observeRecords
    }

    private func finishWork() {
        working = false
        if reloadPending {
            reloadPending = false
            Task { await reload() }
        }
    }

    func switchContainer() async {
        guard !working else { return }
        SharedAttendance.acceptCurrentContainer()
        pendingUndo = nil
        snapshot = Snapshot(log: AttendanceLog())
        loaded = false
        await reload()
        SharedAttendance.refreshWidgets()
    }

    private var holidaysLoading: Set<Int> = []
    private var holidayRetryAfter: [Int: Date] = [:]
    private var loadGeneration = 0

    func reload() async {
        guard !working else { reloadPending = true; return }
        route = SharedAttendance.route
        loadGeneration += 1
        let generation = loadGeneration
        let current = log
        do {
            let update = try await Task.detached {
                let saved = try SharedAttendance.store(requireGroup: false).load()
                return Snapshot.updated(log: saved, previous: current)
            }.value
            guard generation == loadGeneration else { return }
            if let update { snapshot = update }
            loaded = true
            migrationFailed = false
        } catch {
            guard generation == loadGeneration else { return }
            loaded = false
            migrationFailed = route != .disconnected && error is SharedAttendance.StorageIssue
            self.error = error.localizedDescription
        }
    }

    func clockIn() async {
        let now = Date.now
        await change {
            try SharedAttendance.clockIn(at: now, requireGroup: false)
        } apply: { changed in
            let time = changed ? WorkTime.date(WorkTime.milliseconds(now)) : nil
            if let time {
                pendingUndo = PendingUndo(time: time, deadline: undoClock.now.advanced(by: .seconds(5)))
            } else if let pendingUndo, pendingUndo.deadline <= undoClock.now {
                self.pendingUndo = nil
            }
            report(time.map { "已打卡 · \(WorkTime.time($0))" } ?? "刚刚已经打卡",
                   feedback: changed ? .success : .warning)
        }
    }

    func add(_ date: Date) async -> Bool {
        await change {
            let result = try SharedAttendance.store(requireGroup: false).add(date)
            SharedAttendance.refreshWidgets()
            return result
        } apply: { _ in
            pendingUndo = nil
            report("已补录 · \(WorkTime.time(date))", feedback: .success)
        }
    }

    func undoClockIn() async {
        guard let pendingUndo, pendingUndo.deadline > undoClock.now else {
            pendingUndo = nil
            report("撤销时间已过", feedback: .warning)
            return
        }
        await remove(pendingUndo.time)
    }

    func expireUndo() async {
        guard let pendingUndo else { return }
        do { try await undoClock.sleep(until: pendingUndo.deadline) }
        catch { return }
        if self.pendingUndo == pendingUndo { self.pendingUndo = nil }
    }

    enum ExportSource: Sendable { case backup, original, privateOriginal }

    func exportBackup(_ source: ExportSource = .backup) async -> Data? {
        guard !working else { return nil }
        working = true
        defer { finishWork() }
        do {
            return try await Task.detached {
                if source != .backup {
                    return try SharedAttendance.originalData(privateSource: source == .privateOriginal)
                }
                return try SharedAttendance.store(requireGroup: false).load().encoded()
            }.value
        } catch {
            reportFileError(error)
            return nil
        }
    }

    func reportFileError(_ error: Error) {
        guard (error as? CocoaError)?.code != .userCancelled else { return }
        reportFailure(error)
    }

    func remove(_ date: Date) async {
        await change {
            let result = try SharedAttendance.store(requireGroup: false).remove(date)
            if result.changed { SharedAttendance.refreshWidgets() }
            return result
        } apply: { changed in
            pendingUndo = nil
            report(changed ? "已删除打卡" : "这笔打卡已不存在",
                   feedback: changed ? .success : .warning)
        }
    }

    func importBackup(_ url: URL) async {
        await change {
            let store = try SharedAttendance.store(requireGroup: false)
            let result = try Self.readExternal(url) { try store.merge(contentsOf: $0) }
            if result.changed { SharedAttendance.refreshWidgets() }
            return result
        } apply: { changed in
            pendingUndo = nil
            report(changed ? "已合并打卡记录" : "没有需要合并的新记录", feedback: .success)
        }
    }

    private struct ReloadAfterRestoreError: LocalizedError {
        let reason: String
        let migrationFailed: Bool

        var errorDescription: String? {
            "备份已写入，但重新载入未完成。请先在设置中点「重新载入」，无需再次恢复。\(reason)"
        }
    }

    func restoreBackup(from url: URL?) async {
        await change {
            let store = try SharedAttendance.store(requireGroup: false, forRecovery: true)
            let result: AttendanceStore.Mutation
            if let url {
                result = try Self.readExternal(url) { try store.restore(contentsOf: $0) }
            } else {
                result = try store.restoreLatest()
            }
            // Refresh only after retrying any migration of the repaired file.
            defer { SharedAttendance.refreshWidgets() }
            do {
                let saved = try SharedAttendance.store(requireGroup: false).load()
                return (result.changed, saved)
            } catch {
                guard result.changed else { throw error }
                throw ReloadAfterRestoreError(reason: error.localizedDescription,
                                              migrationFailed: error is SharedAttendance.StorageIssue)
            }
        } apply: { changed in
            pendingUndo = nil
            migrationFailed = false
            report(changed ? "已恢复打卡记录" : "备份与本机记录相同，未替换", feedback: .success)
        }
    }

    nonisolated private static func readExternal(
        _ url: URL, operation: (URL) throws -> AttendanceStore.Mutation
    ) throws -> AttendanceStore.Mutation {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<AttendanceStore.Mutation, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            result = Result { try operation(coordinatedURL) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw AttendanceError.invalidBackup }
        return try result.get()
    }

    func loadHolidays(for year: String) async {
        guard let number = Int(year), (1...9998).contains(number),
              holidayRetryAfter[number, default: .distantPast] <= .now,
              holidaysLoading.insert(number).inserted else { return }
        defer {
            holidaysLoading.remove(number)
            settledYears.insert(number)
            holidayRetryAfter[number] = Date.now.addingTimeInterval(300)
        }
        settledYears.remove(number)
        if let cached = await Task.detached(operation: { HolidayData.overrides(year: number) }).value {
            replaceHolidayOverrides(cached, for: year)
        }
        if let updated = await Task.detached(operation: { await HolidayData.refresh(year: number) }).value {
            replaceHolidayOverrides(updated, for: year)
        }
    }

    private func replaceHolidayOverrides(_ overrides: [String: Bool], for year: String) {
        let updated = holidays.filter { !$0.key.hasPrefix(year + "-") }.merging(overrides) { _, new in new }
        if updated != holidays { holidays = updated }
    }

    @discardableResult
    private func change(
        _ operation: @escaping @Sendable () throws -> AttendanceStore.Mutation,
        apply: (Bool) -> Void
    ) async -> Bool {
        guard !working else { return false }
        working = true
        loadGeneration += 1
        defer { finishWork() }
        let current = log
        do {
            let (changed, update) = try await Task.detached {
                let result = try operation()
                return (result.changed, Snapshot.updated(log: result.log, previous: current))
            }.value
            if let update { snapshot = update }
            loaded = true
            apply(changed)
            return true
        } catch {
            if let failure = error as? ReloadAfterRestoreError {
                pendingUndo = nil
                notice = nil
                loaded = false
                route = SharedAttendance.route
                migrationFailed = failure.migrationFailed && route != .disconnected
            }
            reportFailure(error)
            return false
        }
    }

    private func reportFailure(_ error: Error) {
        self.error = error.localizedDescription
        feedback = .error
        feedbackID += 1
    }

    private func report(_ message: String, feedback: SensoryFeedback) {
        self.feedback = feedback
        notice = message
        noticeID += 1
        feedbackID += 1
        AccessibilityNotification.Announcement(message).post()
    }
}

private enum HolidayData {
    static func overrides(year: Int) -> [String: Bool]? {
        notice(year: year)?.overrides(following: notice(year: year + 1))
    }

    static func refresh(year: Int) async -> [String: Bool]? {
        async let own = refreshedNotice(year: year)
        async let following = refreshedNotice(year: year + 1)
        let (current, next) = await (own, following)
        return current?.overrides(following: next)
    }

    private static func notice(year: Int, at url: URL?) -> HolidayNotice? {
        guard let url, let data = try? Data(contentsOf: url), data.count <= 262_144 else { return nil }
        return HolidayNotice(data: data, year: year)
    }

    private static func notice(year: Int) -> HolidayNotice? {
        notice(year: year, at: cacheURL(year))
            ?? notice(year: year, at: Bundle.main.url(forResource: "holidays-\(year)", withExtension: "json"))
    }

    private static func refreshedNotice(year: Int) async -> HolidayNotice? {
        guard let path = cacheURL(year) else { return notice(year: year) }
        if let cached = notice(year: year, at: path),
           let modified = try? path.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           (0..<(7 * 86_400)).contains(Date.now.timeIntervalSince(modified)) {
            return cached
        }
        let sources = [
            "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json",
            "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/\(year).json"
        ]
        for source in sources {
            guard let url = URL(string: source) else { continue }
            let request = URLRequest(url: url, timeoutInterval: 6)
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 262_144,
                  let valid = HolidayNotice(data: data, year: year) else { continue }
            try? FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: path, options: .atomic)
            return valid
        }
        return notice(year: year)
    }

    private static func cacheURL(_ year: Int) -> URL? {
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
