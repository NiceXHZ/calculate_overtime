import Foundation
import XCTest
@testable import OvertimeCore

final class HolidayCalendarTests: XCTestCase {
    private func bundled() throws -> Data {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: ios.appendingPathComponent("App/Holidays/chinese-days.json"))
    }

    func testOfflineInstallAndScheduledUpdate() throws {
        let data = try bundled()
        let calendar = try XCTUnwrap(HolidayCalendar(data: data))
        XCTAssertEqual(calendar.years, 2004...2027)
        XCTAssertEqual(calendar.days["2027-01-31"], false)
        XCTAssertEqual(calendar.days["2027-02-05"], true)
        XCTAssertEqual(calendar.days["2026-01-04"], false)
        XCTAssertEqual(calendar.days["2025-01-28"], true)
        let now = Date()
        XCTAssertTrue(HolidayCalendar.shouldCheck(now: now, updated: nil, attempted: nil))
        XCTAssertFalse(HolidayCalendar.shouldCheck(now: now, updated: now, attempted: nil))
        XCTAssertFalse(HolidayCalendar.shouldCheck(now: now, updated: nil, attempted: now))
        XCTAssertTrue(HolidayCalendar.shouldCheck(now: now.addingTimeInterval(7 * 86400), updated: now, attempted: now))
        XCTAssertTrue(HolidayCalendar.shouldCheck(now: now, updated: now.addingTimeInterval(60), attempted: nil))
    }

    func testTruncatedYearWithoutNationalDayIsRejected() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: bundled()) as? [String: [String: String]])
        json["holidays"] = json["holidays"]?.filter { !$0.key.hasPrefix("2027-10-") }
        let data = try JSONSerialization.data(withJSONObject: json)
        XCTAssertTrue(HolidayCalendar(data: data) == nil)
    }

    func testIncompleteOrConflictingResponseCannotReplaceCache() throws {
        let data = try bundled()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: String]])
        XCTAssertNil(HolidayCalendar(data: Data("<html>login</html>".utf8)))
        XCTAssertNil(HolidayCalendar(data: Data(repeating: 32, count: 262145)))
        json["workdays"]?["2027-02-05"] = "conflict"
        XCTAssertNil(HolidayCalendar(data: try JSONSerialization.data(withJSONObject: json)))
        json["workdays"]?["2027-02-05"] = nil
        json["holidays"]?["2027-02-30"] = "invalid"
        XCTAssertNil(HolidayCalendar(data: try JSONSerialization.data(withJSONObject: json)))
        json["holidays"]?["2027-02-30"] = nil
        json["holidays"] = json["holidays"]?.filter { !$0.key.hasPrefix("2027-") }
        XCTAssertNil(HolidayCalendar(data: try JSONSerialization.data(withJSONObject: json)))
    }
}
