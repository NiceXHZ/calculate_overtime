import Foundation

struct DayDetailRows: Sendable {
    struct Row: Identifiable, Sendable {
        let id: Int64
        let count: Int
        let period: PunchPeriod
        let label: String

        var time: Date { WorkTime.date(id) }
    }

    struct Section: Identifiable, Sendable {
        let id: PunchPeriod
        let rows: [Row]
        let punchCount: Int
    }

    let sections: [Section]
    let punchCount: Int

    // The attendance log supplies timestamps in ascending order.
    init(timestamps: [Int64]) {
        self.init(timestamps: timestamps, checkCancellation: {})
    }

    init(timestamps: [Int64], checkCancellation: () throws -> Void) rethrows {
        punchCount = timestamps.count
        var byPeriod: [PunchPeriod: [Row]] = [:]
        var index = 0
        while index < timestamps.count {
            try checkCancellation()
            let timestamp = timestamps[index]
            let time = WorkTime.date(timestamp)
            let period = PunchPeriod(time: time)
            var end = index + 1
            while end < timestamps.count && timestamps[end] == timestamp {
                end += 1
            }
            byPeriod[period, default: []].append(
                Row(id: timestamp, count: end - index, period: period, label: WorkTime.detailTime(time))
            )
            index = end
        }
        sections = PunchPeriod.allCases.compactMap { period in
            byPeriod[period].map { rows in
                Section(id: period, rows: rows, punchCount: rows.reduce(0) { $0 + $1.count })
            }
        }
    }
}
