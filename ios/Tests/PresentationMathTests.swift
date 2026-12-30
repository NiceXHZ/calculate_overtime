import XCTest
@testable import OvertimeCore

final class PresentationMathTests: XCTestCase {
    func testBeijingClockAcrossPeriodBoundaries() {
        let midnight = Date(timeIntervalSince1970: 16 * 3600)
        for (hour, expected) in [(0, PunchPeriod.overnight), (6, .morning), (12, .noon),
                                 (14, .afternoon), (18, .evening), (24, .overnight)] {
            let dial = PresentationMath.dial(at: midnight.addingTimeInterval(Double(hour * 3600)))
            XCTAssertEqual(dial.period, expected)
            XCTAssertEqual(dial.hour, Double(hour % 12 * 30))
            XCTAssertEqual(dial.minute, 0)
        }
        let halfPast = PresentationMath.dial(at: midnight.addingTimeInterval(66630))
        XCTAssertEqual(halfPast.hour, 195.25)
        XCTAssertEqual(halfPast.minute, 183)
    }

    func testWeekScrubbingClampsToVisibleRows() {
        for count in 4...6 {
            let height = Double(count) * 50
            XCTAssertEqual(PresentationMath.week(at: -1, height: height, count: count), 0)
            XCTAssertEqual(PresentationMath.week(at: 50, height: height, count: count), 1)
            XCTAssertEqual(PresentationMath.week(at: height + 1, height: height, count: count), count - 1)
            XCTAssertEqual(PresentationMath.week(at: height, height: height, count: count), count - 1)
        }
        XCTAssertNil(PresentationMath.week(at: .nan, height: 300, count: 6))
        XCTAssertNil(PresentationMath.week(at: 0, height: 0, count: 6))
        XCTAssertNil(PresentationMath.week(at: 0, height: 300, count: 0))
    }
}
