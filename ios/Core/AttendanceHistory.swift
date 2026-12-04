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

        let count: Int
        let periods: [PeriodSummary]

        init(timestamps: [Int64]) {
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
    }

    let months: [Month]
    let dayCount: Int
    let summaries: [String: DaySummary]

    init(log: AttendanceLog) {
        let recordedDays = log.dates.reversed().filter { log.entryCount(on: $0) > 0 }
        let grouped = Dictionary(grouping: recordedDays) { String($0.prefix(7)) }
        months = grouped.keys.sorted(by: >).map { Month(id: $0, days: grouped[$0, default: []]) }
        dayCount = recordedDays.count
        summaries = Dictionary(uniqueKeysWithValues: recordedDays.map {
            ($0, DaySummary(timestamps: log.timestamps(on: $0)))
        })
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
