import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

enum AttendanceError: LocalizedError {
    case invalidBackup, tooLarge, invalidChange, unavailable, noBackup
    case migrationPending
    case system(Int32)

    var errorDescription: String? {
        switch self {
        case .migrationPending: "两份记录都可读取，迁移尚未完成。请分别导出原件并检查存储空间，暂不替换记录。"
        case .noBackup: "没有可用的本机自动备份，请选择 JSON 备份文件恢复。"
        case .invalidBackup: "记录格式有误，请选择有效的 JSON 备份。"
        case .tooLarge: "记录文件超过 8 MB。"
        case .invalidChange: "该时间已经记录，或选择了未来时间。"
        case .unavailable: "小组件无法访问打卡记录，请检查安装时是否保留了扩展。"
        case .system: "无法读写本机记录，请稍后再试。"
        }
    }
}

enum WorkTime {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = WorkTime.zone
        calendar.firstWeekday = 2
        return calendar
    }()

    static func day(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func start(_ key: String) -> Date? {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]),
              let day = Int(parts[2]), let date = calendar.date(from: .init(year: year, month: month, day: day)),
              Self.day(date) == key else { return nil }
        return date
    }

    static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    static func date(_ milliseconds: Int64) -> Date {
        Date(timeIntervalSince1970: Double(milliseconds) / 1000)
    }

    static func time(_ date: Date, includesSeconds: Bool = false, showsPeriod: Bool = true) -> String {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return clockTime(hour: parts.hour!, minute: parts.minute!,
                         second: includesSeconds ? parts.second : nil, showsPeriod: showsPeriod)
    }

    static func timeOfDay(minutes: Int) -> String {
        let minutes = min(max(minutes, 0), 1439)
        return clockTime(hour: minutes / 60, minute: minutes % 60, second: nil, showsPeriod: true)
    }

    static func timeRange(from first: Date, through last: Date, showsPeriod: Bool = true) -> String {
        let start = time(first, showsPeriod: showsPeriod)
        let end = time(last, showsPeriod: showsPeriod)
        if start == end { return start }
        let endNeedsPeriod = showsPeriod && PunchPeriod(time: first) != PunchPeriod(time: last)
        return start + " – " + time(last, showsPeriod: endNeedsPeriod)
    }

    private static func clockTime(hour: Int, minute: Int, second: Int?, showsPeriod: Bool) -> String {
        let twelveHour = (hour + 11) % 12 + 1
        let clock = String(format: "%02d:%02d", twelveHour, minute)
        let suffix = second.map { String(format: ":%02d", $0) } ?? ""
        let prefix = showsPeriod ? PunchPeriod(hour: hour).rawValue + " " : ""
        return prefix + clock + suffix
    }

    static func detailTime(_ date: Date) -> String {
        let timeWithSeconds = time(date, includesSeconds: true, showsPeriod: false)
        let fraction = (milliseconds(date) % 1000 + 1000) % 1000
        return timeWithSeconds + String(format: ".%03lld", fraction)
    }

    static func duration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes < 60 ? "\(minutes) 分钟" : "\(minutes / 60) 小时 \(minutes % 60) 分"
    }
}

private enum JSONValue: Codable, Equatable, Sendable {
    case string(String), integer(Int64), number(Double), bool(Bool), array([Self]), object([String: Self]), null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Int64.self) { self = .integer(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([Self].self) { self = .array(value) }
        else { self = .object(try container.decode([String: Self].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

struct PunchRow: Identifiable {
    struct ID: Hashable {
        let milliseconds: Int64
        let occurrence: Int
    }

    let id: ID
    var time: Date { WorkTime.date(id.milliseconds) }
}

struct WidgetClockFeedback: Codable, Equatable {
    enum Kind: String, Codable { case recorded, duplicate, failed }
    let kind: Kind
    let time: Date

    var expiry: Date { time.addingTimeInterval(15) }

    func isVisible(at now: Date, in log: AttendanceLog?) -> Bool {
        guard time <= now, now < expiry else { return false }
        switch kind {
        case .recorded: return log?.contains(time) == true
        case .duplicate: return log?.hasRecentPunch(near: time) == true
        case .failed: return true
        }
    }
}

struct AttendanceLog: Equatable, Sendable {
    static let maxBytes = 8 * 1024 * 1024

    private struct Day: Equatable, Sendable {
        var times: [Int64] = []
        var fields: [String: JSONValue] = [:]
    }

    private var days: [String: Day] = [:]

    init() {}

    init(data: Data, repairRoundedMidnight: Bool = false) throws {
        guard data.count <= Self.maxBytes else { throw AttendanceError.tooLarge }
        guard let raw = try? JSONDecoder().decode([String: [String: JSONValue]].self, from: data) else {
            throw AttendanceError.invalidBackup
        }
        let standard = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions.insert(.withFractionalSeconds)

        var relocated: [String: [Int64]] = [:]
        for (key, var fields) in raw {
            guard let start = WorkTime.start(key), let entries = fields.removeValue(forKey: "entries") else {
                throw AttendanceError.invalidBackup
            }
            let values: [JSONValue]
            if case .array(let array) = entries { values = array } else { values = [entries] }
            let times = try values.compactMap { value -> Int64? in
                let milliseconds: Int64
                switch value {
                case .integer(let number) where (-8_640_000_000_000_000...8_640_000_000_000_000).contains(number):
                    milliseconds = number
                case .string(let string):
                    let pattern = #"^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d{1,3})?(Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$"#
                    guard string.range(of: pattern, options: .regularExpression) != nil,
                          WorkTime.start(String(string.prefix(10))) != nil,
                          let date = fractional.date(from: string) ?? standard.date(from: string) else {
                        throw AttendanceError.invalidBackup
                    }
                    milliseconds = WorkTime.milliseconds(date)
                default: throw AttendanceError.invalidBackup
                }
                let date = WorkTime.date(milliseconds)
                guard WorkTime.calendar.component(.era, from: date) == 1 else {
                    throw AttendanceError.invalidBackup
                }
                let actualDay = WorkTime.day(date)
                if actualDay == key { return milliseconds }
                if repairRoundedMidnight, case .integer = value,
                   date == WorkTime.calendar.date(byAdding: .day, value: 1, to: start) {
                    // 早期 iOS 版本可能把当天最后一个带小数的时间进位到午夜。
                    relocated[actualDay, default: []].append(milliseconds)
                    return nil
                }
                throw AttendanceError.invalidBackup
            }
            days[key] = Day(times: times.sorted(), fields: fields)
        }
        for (key, times) in relocated {
            var day = days[key] ?? Day()
            day.times.append(contentsOf: times)
            day.times.sort()
            days[key] = day
        }
    }

    var dates: [String] { days.keys.sorted() }

    var latest: Date? { days.values.compactMap { $0.times.last }.max().map(WorkTime.date) }

    func timestamps(on key: String) -> [Int64] { days[key]?.times ?? [] }

    func entries(on key: String) -> [Date] { (days[key]?.times ?? []).map(WorkTime.date) }

    func rows(on key: String) -> [PunchRow] {
        var counts: [Int64: Int] = [:]
        return (days[key]?.times ?? []).map { milliseconds in
            let occurrence = counts[milliseconds, default: 0]
            counts[milliseconds] = occurrence + 1
            return PunchRow(id: .init(milliseconds: milliseconds, occurrence: occurrence))
        }
    }

    func entryCount(on key: String) -> Int { days[key]?.times.count ?? 0 }

    func contains(_ date: Date) -> Bool {
        let time = WorkTime.milliseconds(date)
        return days[WorkTime.day(WorkTime.date(time))]?.times.contains(time) ?? false
    }

    func hasRecentPunch(near time: Date) -> Bool {
        let nearbyDays = Set([-3.0, 0, 3].map { WorkTime.day(time.addingTimeInterval($0)) })
        let milliseconds = WorkTime.milliseconds(time)
        return nearbyDays.contains { key in
            days[key]?.times.contains { abs(milliseconds - $0) < 3000 } ?? false
        }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(days.mapValues { day in
            var fields = day.fields
            fields["entries"] = .array(day.times.map(JSONValue.integer))
            return fields
        })
        guard data.count <= Self.maxBytes else { throw AttendanceError.tooLarge }
        return data
    }

    func merging(_ other: Self) -> Self {
        var result = self
        for (key, incoming) in other.days {
            guard let current = days[key] else {
                result.days[key] = incoming
                continue
            }
            let localCounts = Dictionary(grouping: current.times, by: { $0 }).mapValues(\.count)
            let incomingCounts = Dictionary(grouping: incoming.times, by: { $0 }).mapValues(\.count)
            let times = localCounts.merging(incomingCounts, uniquingKeysWith: max)
                .flatMap { time, count in Array(repeating: time, count: count) }.sorted()
            result.days[key] = Day(times: times, fields: current.fields.merging(incoming.fields) { current, _ in current })
        }
        return result
    }

    mutating func insert(_ date: Date) throws {
        let time = WorkTime.milliseconds(date)
        let key = WorkTime.day(WorkTime.date(time))
        var day = days[key] ?? Day()
        guard !day.times.contains(time) else { throw AttendanceError.invalidChange }
        day.times.append(time)
        day.times.sort()
        days[key] = day
    }

    mutating func remove(_ date: Date) -> Bool {
        let time = WorkTime.milliseconds(date)
        let key = WorkTime.day(WorkTime.date(time))
        guard var day = days[key], let index = day.times.lastIndex(of: time) else { return false }
        day.times.remove(at: index)
        days[key] = day
        return true
    }

    func overtime(on key: String, cutoff: Int, holiday: Bool?) -> Int {
        guard let start = WorkTime.start(key), let times = days[key]?.times, let last = times.last else { return 0 }
        let weekday = WorkTime.calendar.component(.weekday, from: start)
        let isOff = holiday ?? (weekday == 1 || weekday == 7)
        if isOff {
            guard times.count > 1, let first = times.first else { return 0 }
            return Int((last - first) / 1000)
        }
        let minuteOfDay = min(max(cutoff, 0), 1439)
        guard let cutoffDate = WorkTime.calendar.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60,
                                                      second: 0, of: start) else { return 0 }
        return max(0, Int((last - WorkTime.milliseconds(cutoffDate)) / 1000))
    }
}

struct AttendanceStore: Sendable {
    typealias Mutation = (changed: Bool, log: AttendanceLog)

    let directory: URL

    private var file: URL { directory.appendingPathComponent("attendance.json") }

    func load() throws -> AttendanceLog {
        try locked { try read() }
    }

    func clockIn(at now: Date = .now) throws -> Bool {
        try recordClockIn(at: now).changed
    }

    func recordClockIn(at now: Date) throws -> Mutation {
        try update { try Self.insertClockIn(at: now, in: &$0) }
    }

    @discardableResult
    func add(_ date: Date) throws -> Mutation {
        guard date <= .now else { throw AttendanceError.invalidChange }
        return try update { log in
            try log.insert(date)
            return true
        }
    }

    func remove(_ date: Date) throws -> Mutation {
        try update { $0.remove(date) }
    }

    func merge(contentsOf url: URL) throws -> Mutation {
        try merge(readBounded(FileHandle(forReadingFrom: url)))
    }

    private func readBounded(_ file: FileHandle) throws -> Data {
        defer { try? file.close() }

        var data = Data()
        let limit = AttendanceLog.maxBytes
        while let chunk = try file.read(upToCount: min(64 * 1024, limit - data.count + 1)),
              !chunk.isEmpty {
            guard chunk.count <= limit - data.count else { throw AttendanceError.tooLarge }
            data.append(chunk)
        }
        return data
    }

    @discardableResult
    func merge(_ data: Data) throws -> Mutation {
        let incoming = try AttendanceLog(data: data)
        return try update { log in
            let combined = log.merging(incoming)
            guard combined != log else { return false }
            log = combined
            return true
        }
    }

    func migrateRecords(into shared: AttendanceStore) throws {
        guard directory.standardizedFileURL != shared.directory.standardizedFileURL,
              FileManager.default.fileExists(atPath: file.path) else { return }
        try locked {
            guard FileManager.default.fileExists(atPath: file.path) else { return }
            let data = try read().encoded()
            try shared.merge(data)
            try data.write(to: directory.appendingPathComponent("attendance-migrated.json"), options: .atomic)
            try FileManager.default.removeItem(at: file)
        }
    }

    private var widgetFeedbackFile: URL { directory.appendingPathComponent("widget-feedback.json") }

    func widgetSnapshot() throws -> (log: AttendanceLog?, feedback: WidgetClockFeedback?) {
        try locked {
            let feedback = try? JSONDecoder().decode(WidgetClockFeedback.self, from: Data(contentsOf: widgetFeedbackFile))
            return (try? read(), feedback)
        }
    }

    @discardableResult
    func recordFromWidget(at time: Date) throws -> WidgetClockFeedback.Kind {
        try locked {
            let kind: WidgetClockFeedback.Kind
            do {
                let inserted = try updateLocked { try Self.insertClockIn(at: time, in: &$0) }.changed
                kind = inserted ? .recorded : .duplicate
            } catch {
                kind = .failed
            }
            let feedback = WidgetClockFeedback(kind: kind, time: WorkTime.date(WorkTime.milliseconds(time)))
            do {
                try JSONEncoder().encode(feedback).write(to: widgetFeedbackFile, options: .atomic)
            } catch {
                // 原子替换失败会留下旧提示。尽量清除它，已保存的打卡仍然有效。
                _ = unlink(widgetFeedbackFile.path)
                if kind == .failed { throw error }
            }
            return kind
        }
    }

    private static func insertClockIn(at now: Date, in log: inout AttendanceLog) throws -> Bool {
        guard !log.hasRecentPunch(near: now) else { return false }
        try log.insert(now)
        return true
    }

    private func update(_ change: (inout AttendanceLog) throws -> Bool) throws -> Mutation {
        try locked { try updateLocked(change) }
    }

    private func updateLocked(_ change: (inout AttendanceLog) throws -> Bool) throws -> Mutation {
        let previous = try localData()
        var log = try decodeLocal(previous)
        let changed = try change(&log)
        if changed { try save(log.encoded(), previous: previous) }
        return (changed, log)
    }

    func recoveryTarget(shared: AttendanceStore) throws -> AttendanceStore {
        guard FileManager.default.fileExists(atPath: file.path) else { return shared }
        do { _ = try load() }
        catch AttendanceError.invalidBackup, AttendanceError.tooLarge { return self }
        do { _ = try shared.load() }
        catch AttendanceError.invalidBackup, AttendanceError.tooLarge { return shared }
        // A failed merge of two healthy files must never turn into an implicit replacement.
        throw AttendanceError.migrationPending
    }

    func rawData() throws -> Data {
        // Export even an oversized original without loading it into the JSON decoder.
        try locked { try Data(contentsOf: file, options: .alwaysMapped) }
    }

    func restore(contentsOf url: URL) throws -> Mutation {
        let incoming = try AttendanceLog(data: readBounded(FileHandle(forReadingFrom: url)))
        let encoded = try incoming.encoded()
        return try locked { try restoreLocked(incoming, encoded: encoded) }
    }

    private static let backupCount = 5

    private func backup(_ index: Int) -> URL {
        directory.appendingPathComponent("attendance-backup-\(index).json")
    }

    func restoreLatest() throws -> Mutation {
        try locked {
            for index in 1...Self.backupCount {
                guard let data = try? readBounded(FileHandle(forReadingFrom: backup(index))),
                      let incoming = try? decodeLocal(data),
                      let encoded = try? incoming.encoded() else { continue }
                return try restoreLocked(incoming, encoded: encoded)
            }
            throw AttendanceError.noBackup
        }
    }

    private func restoreLocked(_ incoming: AttendanceLog, encoded: Data) throws -> Mutation {
        var previous: Data?
        do {
            previous = try localData()
            if let previous, try decodeLocal(previous) == incoming { return (false, incoming) }
        } catch AttendanceError.invalidBackup, AttendanceError.tooLarge {
            // Preserve the exact original outside the rolling backups, including oversized files.
            let damaged = directory.appendingPathComponent("attendance-damaged-\(UUID().uuidString).json")
            try FileManager.default.copyItem(at: file, to: damaged)
            previous = nil
        }
        try save(encoded, previous: previous)
        return (true, incoming)
    }

    private func save(_ data: Data, previous: Data?) throws {
        if let previous {
            // Only rotate our fixed slots. A failed backup must leave the active file intact.
            for index in 1...Self.backupCount where FileManager.default.fileExists(atPath: backup(index).path) {
                guard try backup(index).resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    throw AttendanceError.system(EINVAL)
                }
            }
            for index in (2...Self.backupCount).reversed() {
                if rename(backup(index - 1).path, backup(index).path) != 0 {
                    let code = errno
                    guard code == ENOENT else { throw AttendanceError.system(code) }
                }
            }
            try previous.write(to: backup(1), options: .atomic)
        }
        try data.write(to: file, options: .atomic)
    }

    private func read() throws -> AttendanceLog {
        try decodeLocal(localData())
    }

    private func decodeLocal(_ data: Data?) throws -> AttendanceLog {
        guard let data else { return AttendanceLog() }
        return try AttendanceLog(data: data, repairRoundedMidnight: true)
    }

    private func localData() throws -> Data? {
        let fd = open(file.path, O_RDONLY)
        guard fd >= 0 else {
            let code = errno
            if code == ENOENT { return nil }
            throw AttendanceError.system(code)
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        return try readBounded(handle)
    }

    private func locked<T>(_ action: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fd = open(directory.appendingPathComponent("attendance.lock").path, O_CREAT | O_RDWR, mode_t(0o600))
        guard fd >= 0 else { throw AttendanceError.system(errno) }
        defer { _ = close(fd) }
        while flock(fd, LOCK_EX) != 0 {
            guard errno == EINTR else { throw AttendanceError.system(errno) }
        }
        return try action()
    }
}
