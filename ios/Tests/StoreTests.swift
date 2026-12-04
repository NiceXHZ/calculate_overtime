import Foundation
import XCTest
@testable import OvertimeCore

final class StoreTests: XCTestCase {
    func testRapidTapsAndShanghaiDay() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AttendanceStore(directory: dir)
        let date = ISO8601DateFormatter().date(from: "2026-12-03T16:00:00Z")!
        XCTAssertTrue(try store.clockIn(at: date))
        XCTAssertFalse(try AttendanceStore(directory: dir).clockIn(at: date.addingTimeInterval(2)))
        XCTAssertTrue(try store.clockIn(at: date.addingTimeInterval(3)))
        let records = try store.load()
        XCTAssertEqual(records.entries(on: "2026-12-04").count, 2)
        XCTAssertEqual(records.latest, date.addingTimeInterval(3))
    }

    func testImportPreservesFieldsAndDuplicateMultiplicity() throws {
        let raw = Data(#"{"2026-12-04":{"tag":"保留","entries":["2026-12-04T18:30:00.123+08:00","2026-12-04T18:30:00.123+08:00"]}}"#.utf8)
        let backup = try AttendanceLog(data: raw)
        let merged = backup.merging(backup)
        XCTAssertEqual(merged.entries(on: "2026-12-04").count, 2)
        XCTAssertEqual(try AttendanceLog(data: merged.encoded()), backup)
        XCTAssertTrue(String(decoding: try merged.encoded(), as: UTF8.self).contains("保留"))
    }

    func testInvalidImportLeavesSavedRecordsIntact() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let date = ISO8601DateFormatter().date(from: "2026-12-03T16:00:00Z")!
        XCTAssertTrue(try store.clockIn(at: date))
        let invalid = Data(#"{"2026-12-04":{"entries":"2026-12-03T24:00:00+08:00"}}"#.utf8)
        XCTAssertThrowsError(try store.merge(invalid))
        XCTAssertEqual(try store.load().entries(on: "2026-12-04"), [date])
    }

    func testDuplicateProtectionSpansShanghaiMidnight() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let date = ISO8601DateFormatter().date(from: "2026-12-03T15:59:59Z")!
        XCTAssertTrue(try store.clockIn(at: date))
        XCTAssertFalse(try store.clockIn(at: date.addingTimeInterval(1)))
        XCTAssertTrue(try store.clockIn(at: date.addingTimeInterval(3)))
    }

    func testDuplicateProtectionWhenLaterTapAcquiresLockFirst() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let midnight = ISO8601DateFormatter().date(from: "2026-12-03T16:00:00Z")!
        XCTAssertTrue(try store.clockIn(at: midnight))
        XCTAssertFalse(try store.clockIn(at: midnight.addingTimeInterval(-1)))
    }

    func testHolidayOverrideAndWorkdayCutoff() throws {
        let raw = Data(#"{"2026-12-04":{"entries":["2026-12-04T09:00:00+08:00","2026-12-04T18:30:00+08:00"]}}"#.utf8)
        let log = try AttendanceLog(data: raw)
        XCTAssertEqual(log.overtime(on: "2026-12-04", cutoff: 17 * 60 + 30, holiday: nil), 3600)
        XCTAssertEqual(log.overtime(on: "2026-12-04", cutoff: 17 * 60 + 30, holiday: true), 34200)
    }
}
