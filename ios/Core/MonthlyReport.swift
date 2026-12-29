import Foundation

struct ReportMonthSelection {
    private var selected: Date?

    func month(todayKey: String) -> Date {
        selected ?? Self.current(todayKey: todayKey)
    }

    static func current(todayKey: String) -> Date {
        WorkTime.start(String(todayKey.prefix(7)) + "-01") ?? WorkTime.calendar.dateInterval(of: .month, for: .now)!.start
    }

    mutating func select(_ month: Date, todayKey: String) {
        selected = month == Self.current(todayKey: todayKey) ? nil : month
    }
}

struct MonthlyReport: Equatable, Identifiable, Sendable {
    struct Day: Equatable, Identifiable, Sendable {
        let key: String
        let number: Int
        let punches: Int
        let overtimeSeconds: Int
        let isToday: Bool

        var id: String { key }

        var heatLevel: Int {
            switch overtimeSeconds {
            case 0: 0
            case ..<3600: 1
            case ..<10800: 2
            case ..<21600: 3
            default: 4
            }
        }
    }

    let month: Date
    let monthKey: String
    var id: String { monthKey }
    let days: [Day]
    let calendarRows: [[Day?]]
    let totalSeconds: Int
    let recordedDayCount: Int
    let overtimeDayCount: Int
    let punchCount: Int
    let weekTotals: [Int]
    let busiest: Day?
    let csvRows: [String]
    let hasHolidayData: Bool
    let cutoff: Int

    init(month: Date, todayKey: String, log: AttendanceLog, cutoff: Int, holidays: [String: Bool]) {
        let calendar = WorkTime.calendar
        let first = calendar.dateInterval(of: .month, for: month)?.start ?? month
        self.month = first
        let cutoffMinutes = min(max(cutoff, 0), 1439)
        self.cutoff = cutoffMinutes
        monthKey = String(WorkTime.day(first).prefix(7))
        let yearPrefix = String(WorkTime.day(first).prefix(4)) + "-"
        hasHolidayData = holidays.keys.contains { $0.hasPrefix(yearPrefix) }
        let monthRange = calendar.range(of: .day, in: .month, for: first) ?? 1..<1
        let summaries: [Day] = monthRange.compactMap { ordinal in
            guard let date = calendar.date(byAdding: .day, value: ordinal - 1, to: first),
                  calendar.isDate(date, equalTo: first, toGranularity: .month) else { return nil }
            let key = WorkTime.day(date)
            return Day(key: key, number: calendar.component(.day, from: date), punches: log.entryCount(on: key),
                       overtimeSeconds: log.overtime(on: key, cutoff: cutoffMinutes, holiday: holidays[key]),
                       isToday: key == todayKey)
        }
        days = summaries
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        var cells: [Day?] = Array(repeating: nil, count: offset) + summaries.map(Optional.some)
        let remainder = cells.count % 7
        if remainder != 0 { cells.append(contentsOf: Array(repeating: nil, count: 7 - remainder)) }
        calendarRows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<($0 + 7)]) }
        weekTotals = calendarRows.map { row in row.reduce(0) { $0 + ($1?.overtimeSeconds ?? 0) } }
        totalSeconds = weekTotals.reduce(0, +)

        let recorded = summaries.filter { $0.punches > 0 }
        let overtimeDays = recorded.filter { $0.overtimeSeconds > 0 }
        recordedDayCount = recorded.count
        overtimeDayCount = overtimeDays.count
        punchCount = recorded.reduce(0) { $0 + $1.punches }
        busiest = overtimeDays.max { $0.overtimeSeconds < $1.overtimeSeconds }
        csvRows = recorded.map { "\($0.key),\($0.punches),\($0.overtimeSeconds)" }
    }
}
