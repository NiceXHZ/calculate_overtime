import Foundation

struct AttendanceHistory {
    struct Month: Identifiable {
        let id: String
        let days: [String]
    }

    let months: [Month]
    let dayCount: Int

    init(log: AttendanceLog) {
        let recordedDays = log.dates.reversed().filter { log.entryCount(on: $0) > 0 }
        let grouped = Dictionary(grouping: recordedDays) { String($0.prefix(7)) }
        months = grouped.keys.sorted(by: >).map { Month(id: $0, days: grouped[$0, default: []]) }
        dayCount = recordedDays.count
    }

    func defaultMonth(at date: Date) -> Month? {
        let current = String(WorkTime.day(date).prefix(7))
        return months.first { $0.id <= current } ?? months.first
    }

    func filtered(keeping matches: (String) -> Bool) -> [Month] {
        months.compactMap { month in
            let days = month.days.filter(matches)
            return days.isEmpty ? nil : Month(id: month.id, days: days)
        }
    }
}
