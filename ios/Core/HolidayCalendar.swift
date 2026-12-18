import Foundation

/// A complete chinese-days snapshot, keyed by the actual Beijing date.
struct HolidayCalendar: Sendable {
    private struct Payload: Decodable {
        let holidays: [String: String]
        let workdays: [String: String]
    }

    static let limit = 262_144
    let days: [String: Bool]
    let years: ClosedRange<Int>

    init?(data: Data) {
        guard data.count <= Self.limit,
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              Set(payload.holidays.keys).isDisjoint(with: payload.workdays.keys) else { return nil }
        let entries = payload.holidays.mapValues { _ in true }.merging(payload.workdays.mapValues { _ in false }) { a, _ in a }
        var counts: [Int: Int] = [:]
        for (date, off) in entries {
            guard date.utf8.count == 10, let year = Int(date.prefix(4)), year >= 2004,
                  WorkTime.start(date) != nil else { return nil }
            if off { counts[year, default: 0] += 1 }
        }
        // Reject partial snapshots, including a truncated last year or missing make-up days.
        guard let last = counts.keys.max(), last >= 2027 else { return nil }
        let years = 2004...last
        let workYears = Set(payload.workdays.keys.compactMap { Int($0.prefix(4)) })
        guard workYears.allSatisfy(years.contains) else { return nil }
        for year in years {
            // A response ending in June can already contain 20 holidays.
            guard counts[year, default: 0] >= 20, workYears.contains(year),
                  entries["\(year)-01-01"] == true, entries["\(year)-10-01"] == true else { return nil }
        }
        self.days = entries
        self.years = years
    }

    static func shouldCheck(now: Date, updated: Date?, attempted: Date?) -> Bool {
        if let updated, (0..<(7 * 86400)).contains(now.timeIntervalSince(updated)) { return false }
        if let attempted, (0..<3600).contains(now.timeIntervalSince(attempted)) { return false }
        return true
    }
}
