import XCTest
@testable import OvertimeCore

final class HistorySearchTests: XCTestCase {
    private func sample() throws -> AttendanceLog {
        var log = AttendanceLog()
        for key in ["2025-01-03", "2025-12-05", "2026-01-02", "2026-01-03"] {
            try log.insert(XCTUnwrap(WorkTime.start(key)))
        }
        return log
    }

    @MainActor
    func testBackgroundResultsKeepOrderCountsAndWhitespaceHandling() async throws {
        let history = AttendanceHistory(log: try sample())
        let key = history.searchKey("  周 五  ")
        let result = await history.results(for: key)
        XCTAssertEqual(result?.key, key)
        XCTAssertEqual(result?.count, 3)
        XCTAssertEqual(result?.months.map(\.days), [["2026-01-02"], ["2025-12-05"], ["2025-01-03"]])
        XCTAssertNotEqual(key, history.searchKey("周六"))
        let empty = await history.results(for: history.searchKey("  "))
        XCTAssertNil(empty)
        let missing = await history.results(for: history.searchKey("周日"))
        XCTAssertEqual(missing?.count, 0)
    }

    @MainActor
    func testSameCountReplacementInvalidatesResults() async throws {
        var log = try sample()
        let old = AttendanceHistory(log: log)
        let key = old.searchKey("周五")
        _ = log.remove(try XCTUnwrap(WorkTime.start("2026-01-02")))
        try log.insert(XCTUnwrap(WorkTime.start("2026-01-04")))
        let new = AttendanceHistory(log: log, reusing: old)
        XCTAssertEqual(old.dayCount, new.dayCount)
        let stale = await new.results(for: key)
        XCTAssertNil(stale)
        let fresh = await new.results(for: new.searchKey("周五"))
        XCTAssertEqual(fresh?.count, 2)
    }

    func testSearchStopsAtMonthBoundary() throws {
        let history = AttendanceHistory(log: try sample())
        var checks = 0
        XCTAssertThrowsError(try history.search("周五") {
            checks += 1
            if checks == 2 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checks, 2)
    }
}
