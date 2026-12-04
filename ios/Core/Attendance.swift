import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

enum AttendanceError: LocalizedError {
    case invalidBackup, tooLarge, invalidChange, unavailable
    case system(Int32)

    var errorDescription: String? {
        switch self {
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
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.firstWeekday = 2
        return calendar
    }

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

    static func time(_ date: Date, includesSeconds: Bool = false) -> String {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        if includesSeconds { return String(format: "%02d:%02d:%02d", parts.hour!, parts.minute!, parts.second!) }
        return String(format: "%02d:%02d", parts.hour!, parts.minute!)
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
}

struct AttendanceLog: Equatable, Sendable {
    static let maxBytes = 8 * 1024 * 1024

    private struct Day: Equatable, Sendable {
        var times: [Int64] = []
        var fields: [String: JSONValue] = [:]
    }

    private var days: [String: Day] = [:]

    init() {}

    init(data: Data) throws {
        guard data.count <= Self.maxBytes else { throw AttendanceError.tooLarge }
        guard let raw = try? JSONDecoder().decode([String: [String: JSONValue]].self, from: data) else {
            throw AttendanceError.invalidBackup
        }
        let standard = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions.insert(.withFractionalSeconds)

        for (key, var fields) in raw {
            guard WorkTime.start(key) != nil, let entries = fields.removeValue(forKey: "entries") else {
                throw AttendanceError.invalidBackup
            }
            let values: [JSONValue]
            if case .array(let array) = entries { values = array } else { values = [entries] }
            let times = try values.map { value -> Int64 in
                let milliseconds: Int64
                switch value {
                case .integer(let number) where (-62_135_596_800_000...253_402_300_799_999).contains(number):
                    milliseconds = number
                case .string(let string):
                    let pattern = #"^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d{1,3})?(Z|[+-]\d{2}:\d{2})$"#
                    guard string.range(of: pattern, options: .regularExpression) != nil,
                          WorkTime.start(String(string.prefix(10))) != nil,
                          let date = fractional.date(from: string) ?? standard.date(from: string) else {
                        throw AttendanceError.invalidBackup
                    }
                    milliseconds = WorkTime.milliseconds(date)
                default: throw AttendanceError.invalidBackup
                }
                guard WorkTime.day(WorkTime.date(milliseconds)) == key else { throw AttendanceError.invalidBackup }
                return milliseconds
            }
            days[key] = Day(times: times.sorted(), fields: fields)
        }
    }

    var dates: [String] { days.keys.sorted() }

    var latest: Date? { days.values.compactMap { $0.times.last }.max().map(WorkTime.date) }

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
        let key = WorkTime.day(date)
        let time = WorkTime.milliseconds(date)
        var day = days[key] ?? Day()
        guard !day.times.contains(time) else { throw AttendanceError.invalidChange }
        day.times.append(time)
        day.times.sort()
        days[key] = day
    }

    mutating func remove(_ date: Date) -> Bool {
        let key = WorkTime.day(date)
        guard var day = days[key], let index = day.times.lastIndex(of: WorkTime.milliseconds(date)) else { return false }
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
        let end = WorkTime.milliseconds(start) + Int64(cutoff) * 60_000
        return max(0, Int((last - end) / 1000))
    }
}

struct AttendanceStore: Sendable {
    let directory: URL

    private var file: URL { directory.appendingPathComponent("attendance.json") }

    func load() throws -> AttendanceLog {
        try locked { try read() }
    }

    func clockIn(at now: Date = .now) throws -> Bool {
        try update { try Self.insertClockIn(at: now, in: &$0) }.changed
    }

    func add(_ date: Date) throws {
        guard date <= .now else { throw AttendanceError.invalidChange }
        _ = try update { log in try log.insert(date); return true }
    }

    func remove(_ date: Date) throws -> (changed: Bool, log: AttendanceLog) {
        try update { $0.remove(date) }
    }

    func merge(_ data: Data) throws {
        let incoming = try AttendanceLog(data: data)
        _ = try update { log in
            let combined = log.merging(incoming)
            guard combined != log else { return false }
            log = combined
            return true
        }
    }

    private var widgetFeedbackFile: URL { directory.appendingPathComponent("widget-feedback.json") }

    func widgetFeedback() throws -> WidgetClockFeedback? {
        try locked {
            do { return try JSONDecoder().decode(WidgetClockFeedback.self, from: Data(contentsOf: widgetFeedbackFile)) }
            catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        }
    }

    func recordFromWidget(at time: Date) throws {
        try locked {
            let kind: WidgetClockFeedback.Kind
            do {
                var log = try read()
                let inserted = try Self.insertClockIn(at: time, in: &log)
                if inserted { try log.encoded().write(to: file, options: .atomic) }
                kind = inserted ? .recorded : .duplicate
            } catch {
                kind = .failed
            }
            let feedback = WidgetClockFeedback(kind: kind, time: time)
            try JSONEncoder().encode(feedback).write(to: widgetFeedbackFile, options: .atomic)
        }
    }

    private static func insertClockIn(at now: Date, in log: inout AttendanceLog) throws -> Bool {
        let nearbyDays = Set([-3.0, 0, 3].map { WorkTime.day(now.addingTimeInterval($0)) })
        let milliseconds = WorkTime.milliseconds(now)
        guard !nearbyDays.contains(where: { key in
            log.entries(on: key).contains { abs(milliseconds - WorkTime.milliseconds($0)) < 3000 }
        }) else { return false }
        try log.insert(now)
        return true
    }

    private func update(_ change: (inout AttendanceLog) throws -> Bool) throws -> (changed: Bool, log: AttendanceLog) {
        try locked {
            var log = try read()
            let changed = try change(&log)
            if changed { try log.encoded().write(to: file, options: .atomic) }
            return (changed, log)
        }
    }

    private func read() throws -> AttendanceLog {
        do { return try AttendanceLog(data: Data(contentsOf: file)) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return AttendanceLog() }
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
