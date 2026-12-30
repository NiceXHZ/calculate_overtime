import Foundation

struct AttendanceHistory: Sendable {
    struct Month: Identifiable, Sendable {
        let id: String
        let days: [String]
    }

    struct DaySummary: Sendable {
        struct PeriodSummary: Identifiable, Sendable {
            let id: PunchPeriod
            let timeRange: String
            let count: Int
        }

        let monthDay: String
        let weekdayLabel: String
        private let weekend: Bool
        var dateLabel: String { weekdayLabel.isEmpty ? monthDay : "\(monthDay) \(weekdayLabel)" }

        func isRestDay(holiday: Bool?) -> Bool { holiday ?? weekend }

        let count: Int
        let periods: [PeriodSummary]
        private let searchLabels: [String]

        init(key: String, timestamps: [Int64]) {
            if let date = WorkTime.start(key) {
                let parts = WorkTime.calendar.dateComponents([.year, .month, .day, .weekday], from: date)
                let week = ["日", "一", "二", "三", "四", "五", "六"][(parts.weekday ?? 1) - 1]
                let month = parts.month ?? 1
                let day = parts.day ?? 1
                let padded = String(format: "%02d月%02d日", month, day)
                let natural = "\(month)月\(day)日"
                let year = "\(parts.year ?? 0)年"
                monthDay = padded
                weekdayLabel = "周\(week)"
                weekend = parts.weekday == 1 || parts.weekday == 7
                searchLabels = [key, "\(year)\(padded)星期\(week)", "\(year)\(natural)星期\(week)",
                                "\(year)\(padded)周\(week)", "\(year)\(natural)周\(week)"]
            } else {
                monthDay = key
                weekdayLabel = ""
                weekend = false
                searchLabels = [key]
            }
            count = timestamps.count
            var ranges: [PunchPeriod: (first: Date, last: Date, count: Int)] = [:]
            for timestamp in timestamps {
                let time = WorkTime.date(timestamp)
                let period = PunchPeriod(time: time)
                if let range = ranges[period] {
                    ranges[period] = (range.first, time, range.count + 1)
                } else {
                    ranges[period] = (time, time, 1)
                }
            }
            periods = PunchPeriod.allCases.compactMap { period in
                ranges[period].map { range in
                    PeriodSummary(id: period, timeRange: WorkTime.timeRange(from: range.first, through: range.last,
                                                                           showsPeriod: false),
                                  count: range.count)
                }
            }
        }

        fileprivate func matches(_ query: String) -> Bool {
            searchLabels.contains { $0.range(of: query, options: .literal) != nil }
        }
    }

    struct SearchKey: Equatable, Sendable {
        fileprivate let revision: UUID
        let query: String
    }

    struct SearchResult: Sendable {
        let key: SearchKey
        let months: [Month]
        let count: Int
    }

    private let revision = UUID()
    private let source: AttendanceLog
    let months: [Month]
    let dayCount: Int
    let summaries: [String: DaySummary]

    init(log: AttendanceLog, reusing previous: Self? = nil) {
        source = log
        let recordedDays = log.dates.reversed().filter { log.entryCount(on: $0) > 0 }
        let grouped = Dictionary(grouping: recordedDays) { String($0.prefix(7)) }
        months = grouped.keys.sorted(by: >).map { Month(id: $0, days: grouped[$0, default: []]) }
        dayCount = recordedDays.count
        summaries = Dictionary(uniqueKeysWithValues: recordedDays.map { key in
            let times = log.timestamps(on: key)
            if let previous, previous.source.timestamps(on: key) == times,
               let cached = previous.summaries[key] {
                return (key, cached)
            }
            return (key, DaySummary(key: key, timestamps: times))
        })
    }

    func defaultMonth(at date: Date) -> Month? {
        let current = String(WorkTime.day(date).prefix(7))
        return months.first { $0.id <= current } ?? months.first
    }

    func searchKey(_ query: String) -> SearchKey {
        SearchKey(revision: revision, query: query.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func search(_ query: String) -> [Month] {
        search(query, checkCancellation: {})
    }

    func search(_ query: String, checkCancellation: () throws -> Void) rethrows -> [Month] {
        let compact = query.filter { !$0.isWhitespace }
        return try filtered(checkCancellation: checkCancellation) { summaries[$0]?.matches(compact) ?? false }
    }

    func results(for key: SearchKey) async -> SearchResult? {
        guard key.revision == revision, !key.query.isEmpty, !Task.isCancelled else { return nil }
        let worker = Task.detached(priority: .userInitiated) {
            let matches = try search(key.query, checkCancellation: { try Task.checkCancellation() })
            return SearchResult(key: key, months: matches, count: matches.reduce(0) { $0 + $1.days.count })
        }
        return await withTaskCancellationHandler {
            try? await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    func filtered(keeping matches: (String) -> Bool) -> [Month] {
        filtered(checkCancellation: {}, keeping: matches)
    }

    private func filtered(checkCancellation: () throws -> Void, keeping matches: (String) -> Bool) rethrows -> [Month] {
        try months.compactMap { month in
            try checkCancellation()
            let days = month.days.filter(matches)
            return days.isEmpty ? nil : Month(id: month.id, days: days)
        }
    }
}
