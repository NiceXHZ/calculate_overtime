import Foundation

enum HolidayData {
    struct Snapshot: Sendable {
        let days: [String: Bool]
        let updated: Date?
        var lastYear: Int { days.keys.max().flatMap { Int($0.prefix(4)) } ?? 0 }
    }

    private static var cacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Holidays", isDirectory: true)
            .appendingPathComponent("chinese-days.json")
    }

    private static func calendar(at url: URL?) -> HolidayCalendar? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return HolidayCalendar(data: data)
    }

    static func local() -> Snapshot {
        if let path = cacheURL, let saved = calendar(at: path) {
            let date = try? path.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return Snapshot(days: saved.days, updated: date)
        }
        if let bundled = calendar(at: Bundle.main.url(forResource: "chinese-days", withExtension: "json")) {
            return Snapshot(days: bundled.days, updated: nil)
        }
        // Keep the original two offline notices as an independent fallback.
        var notices: [Int: HolidayNotice] = [:]
        for year in [2025, 2026] {
            guard let url = Bundle.main.url(forResource: "holidays-\(year)", withExtension: "json"),
                  let data = try? Data(contentsOf: url), let notice = HolidayNotice(data: data, year: year) else { continue }
            notices[year] = notice
        }
        var days: [String: Bool] = [:]
        for (year, notice) in notices {
            days.merge(notice.overrides(following: notices[year + 1])) { _, new in new }
        }
        return Snapshot(days: days, updated: nil)
    }

    static func refresh(minimumYear: Int) async throws -> Snapshot {
        let sources = [
            "https://registry.npmmirror.com/chinese-days/latest/files/dist/chinese-days.json",
            "https://cdn.jsdelivr.net/npm/chinese-days/dist/chinese-days.json"
        ]
        guard let path = cacheURL else { throw CocoaError(.fileWriteUnknown) }
        for source in sources {
            guard let url = URL(string: source) else { continue }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            try Task.checkCancellation()
            guard let data = try? await download(request),
                  let calendar = HolidayCalendar(data: data), calendar.years.upperBound >= minimumYear else { continue }
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: path, options: .atomic)
            return Snapshot(days: calendar.days, updated: .now)
        }
        throw URLError(.badServerResponse)
    }

    private static func download(_ request: URLRequest) async throws -> Data {
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength <= Int64(HolidayCalendar.limit) else {
            throw URLError(.badServerResponse)
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < HolidayCalendar.limit else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }
}
