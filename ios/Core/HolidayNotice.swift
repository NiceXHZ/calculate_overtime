import Foundation

struct HolidayNotice: Sendable {
    private struct Payload: Decodable {
        struct Day: Decodable {
            let date: String
            let isOffDay: Bool
        }

        let year: Int
        let days: [Day]
    }

    let year: Int
    private let days: [String: Bool]

    init?(data: Data, year: Int) {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.year == year, !payload.days.isEmpty else { return nil }
        let prefix = "\(year)-"
        let previousDecember = "\(year - 1)-12-"
        guard payload.days.allSatisfy({
            WorkTime.start($0.date) != nil && ($0.date.hasPrefix(prefix) || $0.date.hasPrefix(previousDecember))
        }) else { return nil }
        guard payload.days.contains(where: { $0.date.hasPrefix(prefix) }) else { return nil }
        self.year = year
        days = Dictionary(payload.days.map { ($0.date, $0.isOffDay) }, uniquingKeysWith: { _, last in last })
    }

    func overrides(following: HolidayNotice?) -> [String: Bool] {
        let ownDays = days.filter { $0.key.hasPrefix("\(year)-") }
        guard let following, following.year == year + 1 else { return ownDays }
        let corrections = following.days.filter { $0.key.hasPrefix("\(year)-12-") }
        return ownDays.merging(corrections) { _, new in new }
    }
}
