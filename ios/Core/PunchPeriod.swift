import Foundation

enum PunchPeriod: String, CaseIterable {
    case overnight = "凌晨"
    case morning = "上午"
    case noon = "中午"
    case afternoon = "下午"
    case evening = "晚上"

    init(time: Date) {
        switch WorkTime.calendar.component(.hour, from: time) {
        case ..<6: self = .overnight
        case ..<12: self = .morning
        case ..<14: self = .noon
        case ..<18: self = .afternoon
        default: self = .evening
        }
    }

    struct Group: Identifiable {
        let id: PunchPeriod
        let rows: [PunchRow]

        var timeRange: String {
            guard let first = rows.first, let last = rows.last else { return "" }
            let start = WorkTime.time(first.time)
            let end = WorkTime.time(last.time)
            return start == end ? start : "\(start) – \(end)"
        }
    }

    static func groups(in rows: [PunchRow]) -> [Group] {
        let grouped = Dictionary(grouping: rows) { PunchPeriod(time: $0.time) }
        return allCases.compactMap { period in
            grouped[period].map { Group(id: period, rows: $0) }
        }
    }
}
