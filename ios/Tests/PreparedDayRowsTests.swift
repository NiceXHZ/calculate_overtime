import XCTest
@testable import OvertimeCore

final class PreparedDayRowsTests: XCTestCase {
    func testSameDayChangesInvalidateRowsEvenWhenCountIsUnchanged() {
        let input = PreparedDayRows.Input(day: "2026-12-04", timestamps: [1, 2], mode: .detail)
        let prepared = PreparedDayRows(input)
        XCTAssertEqual(prepared.rows(for: input)?.punchCount, 2)
        XCTAssertNil(prepared.rows(for: .init(day: input.day, timestamps: [1, 3], mode: .detail)))
        XCTAssertNil(prepared.rows(for: .init(day: input.day, timestamps: [], mode: .detail)))
        XCTAssertNil(prepared.rows(for: .init(day: "2026-12-05", timestamps: [1, 2], mode: .detail)))
        XCTAssertNil(prepared.rows(for: .init(day: input.day, timestamps: [1, 2], mode: .preview)))
    }

    func testPreviewKeepsAllDuplicatesAtBoundaryAndLimitsAcrossPeriods() throws {
        let times = (0...12).flatMap { Array(repeating: Int64($0) * 3_600_000, count: 3) }
        let preview = PreparedDayRows.Input(day: "1970-01-01", timestamps: times, mode: .preview)
        let rows = try XCTUnwrap(PreparedDayRows(preview).rows(for: preview))
        XCTAssertEqual(rows.sections.flatMap(\.rows).map(\.id), (3...12).map { Int64($0) * 3_600_000 })
        XCTAssertEqual(rows.punchCount, 30)
        XCTAssertTrue(rows.sections.flatMap(\.rows).allSatisfy { $0.count == 3 })
        let detail = PreparedDayRows.Input(day: preview.day, timestamps: times, mode: .detail)
        XCTAssertEqual(PreparedDayRows(detail).rows(for: detail)?.punchCount, 39)
    }

    func testPreviewHandlesEmptyAndRepeatedTimes() {
        for times in [[], Array(repeating: Int64(42), count: 10_000)] {
            let input = PreparedDayRows.Input(day: "1970-01-01", timestamps: times, mode: .preview)
            let rows = PreparedDayRows(input).rows(for: input)
            XCTAssertEqual(rows?.punchCount, times.count)
            XCTAssertEqual(rows?.sections.flatMap(\.rows).count, times.isEmpty ? 0 : 1)
        }
    }

    func testDetailCancellationStopsBeforeFormattingRemainingRows() {
        var checked = 0
        XCTAssertThrowsError(try DayDetailRows(timestamps: Array(0..<10_000)) {
            checked += 1
            if checked == 5 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checked, 5)
    }
}
