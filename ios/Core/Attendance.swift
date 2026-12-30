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
        guard key.utf8.count == 10 else { return nil }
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
        if (1..<60).contains(seconds) { return "不足 1 分钟" }
        let minutes = seconds / 60
        return minutes < 60 ? "\(minutes) 分钟" : "\(minutes / 60) 小时 \(minutes % 60) 分"
    }
}

private enum JSONValue: Codable, Equatable, Sendable {
    case string(String), integer(Int64), unsigned(UInt64), number(Double), bool(Bool), array([Self]), object([String: Self]), null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Int64.self) { self = .integer(value) }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(UInt64.self) { self = .unsigned(value) }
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
        case .unsigned(let value): try container.encode(value)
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
    private static let isoPattern = #"\A[0-9]{4}-[0-9]{2}-[0-9]{2}T(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\.[0-9]{1,3})?(Z|[+-](?:[01][0-9]|2[0-3]):[0-5][0-9])\z"#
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
            guard let start = WorkTime.start(key),
                  let interval = WorkTime.calendar.dateInterval(of: .day, for: start),
                  let entries = fields.removeValue(forKey: "entries") else {
                throw AttendanceError.invalidBackup
            }
            // Validate against Beijing midnight boundaries once per day, including
            // historical DST changes. The upper bound belongs to the next day.
            let lower = WorkTime.milliseconds(interval.start)
            let upper = WorkTime.milliseconds(interval.end)
            let values: [JSONValue]
            if case .array(let array) = entries { values = array } else { values = [entries] }
            let times = try values.compactMap { value -> Int64? in
                let milliseconds: Int64
                switch value {
                case .integer(let number) where (-8_640_000_000_000_000...8_640_000_000_000_000).contains(number):
                    milliseconds = number
                case .string(let string):
                    guard string.utf8.count <= 29, string.range(of: Self.isoPattern, options: .regularExpression) != nil,
                          WorkTime.start(String(string.prefix(10))) != nil,
                          let date = fractional.date(from: string) ?? standard.date(from: string) else {
                        throw AttendanceError.invalidBackup
                    }
                    milliseconds = WorkTime.milliseconds(date)
                default: throw AttendanceError.invalidBackup
                }
                if lower <= milliseconds && milliseconds < upper { return milliseconds }
                if repairRoundedMidnight, case .integer = value, milliseconds == upper {
                    let actualDay = WorkTime.day(interval.end)
                    guard actualDay.utf8.count == 10 else { throw AttendanceError.invalidBackup }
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
            // Both inputs are sorted. Pair equal occurrences once, preserving
            // the greater multiplicity without grouping or re-sorting the day.
            var local = current.times[...]
            var remote = incoming.times[...]
            var times: [Int64] = []
            times.reserveCapacity(max(local.count, remote.count))
            while let a = local.first, let b = remote.first {
                times.append(min(a, b))
                if a <= b { local.removeFirst() }
                if b <= a { remote.removeFirst() }
            }
            times.append(contentsOf: local)
            times.append(contentsOf: remote)
            result.days[key] = Day(times: times, fields: current.fields.merging(incoming.fields) { current, _ in current })
        }
        return result
    }

    mutating func insert(_ date: Date) throws {
        let time = WorkTime.milliseconds(date)
        let rounded = WorkTime.date(time)
        let key = WorkTime.day(rounded)
        guard key.utf8.count == 10, WorkTime.calendar.component(.era, from: rounded) == 1 else {
            throw AttendanceError.invalidChange
        }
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

    enum CopyError: Error { case stale, preserveExisting }

    static let publicCopyName = "overtime_log.json"
    static let legacyCopyName = "attendance.json"

    // Caller coordinates both Documents paths. Only retire a byte-identical
    // old copy after the replacement has been committed and checked.
    func syncPublicCopy(in documents: URL, matching snapshot: AttendanceLog, route: StorageRoute,
                        firstCheck: Bool, protectExisting: Bool) throws -> Bool {
        guard route != .disconnected else { throw AttendanceError.unavailable }
        let target = documents.appendingPathComponent(Self.publicCopyName)
        let legacy = documents.appendingPathComponent(Self.legacyCopyName)
        guard legacy.standardizedFileURL != file.standardizedFileURL else { throw AttendanceError.unavailable }
        try Task.checkCancellation()
        // An unreadable or non-regular legacy path must never be removed.
        // It also must not block ongoing backups under the new name.
        let legacySize: Int?
        do { legacySize = try Self.regularFileSize(legacy) }
        catch {
            if firstCheck && snapshot.latest == nil { throw CopyError.preserveExisting }
            try syncEmergencyCopy(to: target, matching: snapshot, route: route,
                                  protectExisting: firstCheck || protectExisting)
            return true
        }
        guard firstCheck, let legacySize else {
            try syncEmergencyCopy(to: target, matching: snapshot, route: route,
                                  protectExisting: firstCheck || protectExisting)
            return legacySize != nil
        }

        let data = try snapshot.encoded()
        if snapshot.latest == nil, try readDocument(legacy) != data {
            throw CopyError.preserveExisting
        }
        try syncEmergencyCopy(to: target, matching: snapshot, protectExisting: true, data: data)
        guard legacySize == data.count else { return true }
        guard try readDocument(target) == data else { throw CopyError.preserveExisting }
        guard (try? readDocument(legacy)) == data else { return true }
        try Task.checkCancellation()
        guard unlink(legacy.path) == 0 else { throw AttendanceError.system(errno) }
        return false
    }

    // Only the host app supplies a coordinated Documents URL. The public file
    // is never used as input to a mutation or migration.
    @discardableResult
    func syncEmergencyCopy(to url: URL, matching snapshot: AttendanceLog, route: StorageRoute,
                           protectExisting: Bool = false) throws -> Bool {
        guard route != .disconnected else { throw AttendanceError.unavailable }
        try Task.checkCancellation()
        return try syncEmergencyCopy(to: url, matching: snapshot, protectExisting: protectExisting,
                                     data: snapshot.encoded())
    }

    @discardableResult
    private func syncEmergencyCopy(to url: URL, matching snapshot: AttendanceLog,
                                   protectExisting: Bool, data: Data) throws -> Bool {
        try Task.checkCancellation()
        // The file coordinator owns the destination. Stage changed bytes in
        // private tmp, so a killed writer cannot leave partial JSON in Documents.
        let size = try Self.regularFileSize(url)
        let matches = try size == data.count && readDocument(url) == data
        let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { if !matches { try? FileManager.default.removeItem(at: staged) } }
        if !matches {
            if size != nil && protectExisting { throw CopyError.preserveExisting }
            #if os(iOS)
            try data.write(to: staged, options: [.withoutOverwriting, .completeFileProtection])
            #else
            try data.write(to: staged, options: .withoutOverwriting)
            #endif
            let handle = try FileHandle(forWritingTo: staged)
            defer { try? handle.close() }
            try handle.synchronize()
        }
        return try locked {
            try Task.checkCancellation()
            // Recheck after staging under the same cross-process lock as widget
            // commits. Older files can encode the same log using ISO strings.
            let primary = try localData()
            if primary != data {
                guard try decodeLocal(primary) == snapshot else { throw CopyError.stale }
            }
            if matches {
                // A byte-identical file may have been copied in with a weaker protection class.
                #if os(iOS)
                let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                if attributes[.protectionKey] as? FileProtectionType != .complete {
                    try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
                }
                #endif
                return false
            }
            if let size = try Self.regularFileSize(url) {
                guard primary != nil, !protectExisting else { throw CopyError.preserveExisting }
                // Empty storage is not evidence of an intentional clear. Deleting
                // the last punch or restoring an empty file rotates the prior log
                // into slot one. Never erase an unrelated, still usable copy.
                if snapshot.latest == nil, size <= AttendanceLog.maxBytes {
                    let old = try readDocument(url)
                    if let prior = try? AttendanceLog(data: old), prior.latest != nil {
                        guard let previous = try? readBounded(FileHandle(forReadingFrom: backup(1))),
                              try decodeLocal(previous) == prior else { throw CopyError.preserveExisting }
                    }
                }
            }
            try Task.checkCancellation()
            // Never fall back to a non-atomic copy if the rename fails.
            guard rename(staged.path, url.path) == 0 else { throw AttendanceError.system(errno) }
            return true
        }
    }

    private func readDocument(_ url: URL) throws -> Data {
        // Recheck the opened descriptor in case the public path was swapped.
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw AttendanceError.system(errno) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else {
            throw AttendanceError.invalidBackup
        }
        return try readBounded(file)
    }

    // fileExists also returns false for inaccessible files and dangling links.
    private static func regularFileSize(_ url: URL) throws -> Int? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            let code = errno
            if code == ENOENT { return nil }
            throw AttendanceError.system(code)
        }
        guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else { throw AttendanceError.system(EINVAL) }
        return Int(info.st_size)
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
              try Self.regularFileSize(file) != nil else { return }
        try locked {
            guard try Self.regularFileSize(file) != nil else { return }
            let archive = directory.appendingPathComponent("attendance-migrated.json")
            _ = try Self.regularFileSize(archive)
            try shared.merge(read().encoded())
            // Keep the original bytes. A same-directory rename needs no second
            // copy of the log and leaves the source in place on failure.
            guard rename(file.path, archive.path) == 0 else { throw AttendanceError.system(errno) }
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
        guard try Self.regularFileSize(file) != nil else { return shared }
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
                let slot = backup(index)
                guard try Self.regularFileSize(slot) != nil else { continue }
                // Unreadable is not the same as corrupt: do not silently roll
                // further back when a newer slot is locked or unavailable.
                let data: Data
                do { data = try readDocument(slot) }
                catch AttendanceError.tooLarge { continue }
                guard let incoming = try? decodeLocal(data) else { continue }
                // A valid legacy record may expand beyond the limit during
                // normalization. Never substitute a different backup for it.
                return try restoreLocked(incoming, encoded: incoming.encoded())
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
        guard let previous else {
            try data.write(to: file, options: .atomic)
            return
        }
        for index in 1...Self.backupCount {
            _ = try Self.regularFileSize(backup(index))
        }
        // Prepare both writes before touching history. These private paths are
        // serialized by attendance.lock and reused after a process interruption.
        let next = directory.appendingPathComponent(".attendance-next")
        let prior = directory.appendingPathComponent(".attendance-prior")
        defer {
            _ = unlink(next.path)
            _ = unlink(prior.path)
        }
        try data.write(to: next, options: .atomic)
        try previous.write(to: prior, options: .atomic)
        for index in (2...Self.backupCount).reversed() {
            if rename(backup(index - 1).path, backup(index).path) != 0 {
                let code = errno
                guard code == ENOENT else { throw AttendanceError.system(code) }
            }
        }
        guard rename(prior.path, backup(1).path) == 0 else { throw AttendanceError.system(errno) }
        guard rename(next.path, file.path) == 0 else { throw AttendanceError.system(errno) }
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
