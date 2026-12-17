import Foundation
import XCTest
@testable import OvertimeCore

final class WidgetFeedbackTests: XCTestCase {
    func testFeedbackExpiresAndRequiresMatchingRecords() throws {
        let time = try XCTUnwrap(WorkTime.start("2026-12-04"))
        var log = AttendanceLog()
        try log.insert(time)
        let recorded = WidgetClockFeedback(kind: .recorded, time: time)
        let duplicate = WidgetClockFeedback(kind: .duplicate, time: time.addingTimeInterval(1))
        XCTAssertTrue(recorded.isVisible(at: time, in: log))
        XCTAssertTrue(duplicate.isVisible(at: duplicate.time, in: log))
        XCTAssertFalse(recorded.isVisible(at: time.addingTimeInterval(-1), in: log))
        XCTAssertFalse(recorded.isVisible(at: time.addingTimeInterval(15), in: log))
        XCTAssertFalse(recorded.isVisible(at: time, in: nil))
        XCTAssertFalse(duplicate.isVisible(at: duplicate.time, in: AttendanceLog()))
        XCTAssertTrue(WidgetClockFeedback(kind: .failed, time: time).isVisible(at: time, in: nil))
    }

    func testFeedbackWriteFailureDoesNotUndoPunchAndDoubleFailureThrows() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let time = try XCTUnwrap(WorkTime.start("2026-12-04"))
        let feedback = directory.appendingPathComponent("widget-feedback.json")
        try FileManager.default.createDirectory(at: feedback, withIntermediateDirectories: true)
        XCTAssertEqual(try store.recordFromWidget(at: time), .recorded)
        XCTAssertEqual(try store.recordFromWidget(at: time.addingTimeInterval(1)), .duplicate)
        XCTAssertEqual(try store.load().entries(on: "2026-12-04"), [time])
        try Data("broken".utf8).write(to: directory.appendingPathComponent("attendance.json"))
        XCTAssertThrowsError(try store.recordFromWidget(at: time.addingTimeInterval(4)))
    }
}
