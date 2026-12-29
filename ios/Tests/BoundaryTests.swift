import Foundation
import XCTest
@testable import OvertimeCore

final class BoundaryTests: XCTestCase {
    func testInvalidDatesAndNonCanonicalISOFieldsCannotBeImported() throws {
        for invalid in [
            #"{"10000-01-01":{"entries":[]}}"#,
            #"{"2025-02-29":{"entries":[]}}"#,
            #"{"2026-01-01":{"entries":"2026-01-01T19:00:00+08:00\n"}}"#,
            #"{"2026-01-01":{"entries":"2026-01-01T19:00:00+24:00"}}"#
        ] {
            XCTAssertThrowsError(try AttendanceLog(data: Data(invalid.utf8)), invalid)
        }
    }

    func testLargeUnsignedMetadataSurvivesExportAndMerge() throws {
        let raw = Data(#"{"2026-01-01":{"entries":[],"id":18446744073709551615}}"#.utf8)
        let log = try AttendanceLog(data: raw)
        let exported = try AttendanceLog().merging(log).encoded()
        XCTAssertEqual(exported, raw)
    }

    func testLeapDaySixCalendarRowsAndYearBoundary() throws {
        let log = try AttendanceLog(data: Data(#"{"2024-02-29":{"entries":"2024-02-29T10:30:00Z"},"2024-12-31":{"entries":"2024-12-31T15:59:59.999Z"},"2025-01-01":{"entries":["2024-12-31T16:00:00Z","2025-01-01T02:00:00Z"]}}"#.utf8))
        func report(_ date: String) throws -> MonthlyReport {
            MonthlyReport(month: try XCTUnwrap(WorkTime.start(date)), todayKey: date, log: log, cutoff: 1050,
                          holidays: ["2025-01-01": true])
        }
        let leap = try report("2024-02-29")
        XCTAssertEqual(leap.days.count, 29)
        XCTAssertEqual(leap.totalSeconds, 3600)
        let december = try report("2024-12-31")
        XCTAssertEqual(december.calendarRows.count, 6)
        XCTAssertEqual(december.calendarRows[0][6]?.number, 1)
        XCTAssertEqual(december.csvRows, ["2024-12-31,1,23399"])
        let january = try report("2025-01-01")
        XCTAssertEqual(january.punchCount, 2)
        XCTAssertEqual(january.totalSeconds, 36000)
        XCTAssertEqual(january.weekTotals.reduce(0, +), january.totalSeconds)
    }

    func testExactlyThreeSecondsAcrossNewYearIsANewPunch() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = AttendanceStore(directory: root)
        let newYear = try XCTUnwrap(WorkTime.start("2026-01-01"))
        XCTAssertTrue(try store.clockIn(at: newYear.addingTimeInterval(-2)))
        XCTAssertEqual(try store.recordFromWidget(at: newYear.addingTimeInterval(0.999)), .duplicate)
        XCTAssertEqual(try store.recordFromWidget(at: newYear.addingTimeInterval(1)), .recorded)
        XCTAssertEqual(try store.load().dates, ["2025-12-31", "2026-01-01"])
    }

    func testWeekendMakeupAndWeekdayHolidayAroundDST() throws {
        let log = try AttendanceLog(data: Data(#"{"1991-04-14":{"entries":["1991-04-14T01:30:00+08:00","1991-04-14T03:30:00+09:00"]},"1991-09-15":{"entries":["1991-09-15T01:30:00+09:00","1991-09-15T01:30:00+08:00"]},"2026-01-04":{"entries":["2026-01-04T09:00:00+08:00","2026-01-04T18:00:00+08:00"]},"2026-01-01":{"entries":"2026-01-01T18:30:00+08:00"}}"#.utf8))
        for key in ["1991-04-14", "1991-09-15"] {
            XCTAssertEqual(log.overtime(on: key, cutoff: 1050, holiday: true), 3600)
        }
        XCTAssertEqual(log.overtime(on: "2026-01-04", cutoff: 1050, holiday: false), 1800)
        XCTAssertEqual(log.overtime(on: "2026-01-01", cutoff: 1050, holiday: true), 0)
    }

    func testMonthTracksBeijingNewYearUnlessBrowsingHistory() throws {
        var selection = ReportMonthSelection()
        let end = "2025-12-31"
        let next = "2026-01-01"
        XCTAssertEqual(selection.month(todayKey: end), WorkTime.start("2025-12-01"))
        XCTAssertEqual(selection.month(todayKey: next), WorkTime.start(next))
        let november = try XCTUnwrap(WorkTime.start("2025-11-01"))
        selection.select(november, todayKey: end)
        XCTAssertEqual(selection.month(todayKey: next), november)
        selection.select(try XCTUnwrap(WorkTime.start(next)), todayKey: next)
        XCTAssertEqual(selection.month(todayKey: "2026-02-01"), WorkTime.start("2026-02-01"))
    }

    func testShortOvertimeAndWidgetFeedbackAcrossMidnight() throws {
        XCTAssertEqual(WorkTime.duration(0), "0 分钟")
        XCTAssertEqual(WorkTime.duration(59), "不足 1 分钟")
        XCTAssertEqual(WorkTime.duration(60), "1 分钟")
        let midnight = try XCTUnwrap(WorkTime.start("2026-01-01"))
        let time = midnight.addingTimeInterval(-5)
        let feedback = WidgetClockFeedback(kind: .recorded, time: time)
        var log = AttendanceLog()
        try log.insert(time)
        XCTAssertTrue(feedback.isVisible(at: midnight, in: log))
        XCTAssertFalse(feedback.isVisible(at: midnight.addingTimeInterval(10), in: log))
    }

    func testInterleavedMergeKeepsMaximumMultiplicityAndIsIdempotent() throws {
        let a = try AttendanceLog(data: Data(#"{"1970-01-01":{"entries":[9,5,3,3,1,1],"note":"A"}}"#.utf8))
        let b = try AttendanceLog(data: Data(#"{"1970-01-01":{"entries":[0,1,2,3,3,3,5,6],"note":"B","other":true}}"#.utf8))
        let merged = a.merging(b)
        XCTAssertEqual(merged.timestamps(on: "1970-01-01"), [0,1,1,2,3,3,3,5,6,9])
        XCTAssertEqual(merged.merging(b), merged)
        XCTAssertEqual(merged.merging(a), merged)
        XCTAssertEqual(try merged.encoded(), Data(#"{"1970-01-01":{"entries":[0,1,1,2,3,3,3,5,6,9],"note":"A","other":true}}"#.utf8))
    }

    func testReportNeverIncludesNextMonthAcrossCalendarReform() throws {
        var log = AttendanceLog()
        let october = try XCTUnwrap(WorkTime.start("1582-10-01"))
        try log.insert(try XCTUnwrap(WorkTime.start("1582-10-31")))
        try log.insert(try XCTUnwrap(WorkTime.start("1582-11-01")))
        let report = MonthlyReport(month: october, todayKey: "1582-10-31", log: log, cutoff: 1050, holidays: [:])
        XCTAssertEqual(report.days.last?.key, "1582-10-31")
        XCTAssertEqual(report.punchCount, 1)
        XCTAssertTrue(report.days.allSatisfy { $0.key == String(format: "1582-10-%02d", $0.number) })
        XCTAssertEqual(report.csvRows, ["1582-10-31,1,0"])
    }

    func testValidationUsesActualBeijingDayBoundaries() throws {
        for key in ["1991-04-14", "1991-09-15", "2024-02-29", "2025-12-31"] {
            let start = try XCTUnwrap(WorkTime.start(key))
            let next = try XCTUnwrap(WorkTime.calendar.date(byAdding: .day, value: 1, to: start))
            let lower = WorkTime.milliseconds(start)
            let upper = WorkTime.milliseconds(next)
            func decode(_ time: Int64) throws -> AttendanceLog {
                try AttendanceLog(data: Data(#"{"\#(key)":{"entries":[\#(time)],"checked":true}}"#.utf8))
            }
            XCTAssertThrowsError(try decode(lower - 1))
            XCTAssertEqual(try decode(lower).timestamps(on: key), [lower])
            XCTAssertEqual(try decode(upper - 1).timestamps(on: key), [upper - 1])
            XCTAssertThrowsError(try decode(upper))
            let raw = try decode(lower).encoded()
            XCTAssertTrue(String(decoding: raw, as: UTF8.self).contains(#""checked":true"#))
        }
    }

    func testIncrementalHistoryMatchesFullRebuildAfterReplacementAndDeletion() throws {
        let first = try AttendanceLog(data: Data(#"{"2025-12-30":{"entries":"2025-12-30T08:00:00+08:00"},"2025-12-31":{"entries":"2025-12-31T08:00:00+08:00"},"2026-01-01":{"entries":"2026-01-01T09:00:00+08:00"}}"#.utf8))
        let next = try AttendanceLog(data: Data(#"{"2025-12-30":{"entries":[]},"2025-12-31":{"entries":"2025-12-31T20:00:00+08:00"},"2026-01-01":{"entries":"2026-01-01T09:00:00+08:00"},"2026-02-01":{"entries":"2026-02-01T10:00:00+08:00"}}"#.utf8))
        let history = AttendanceHistory(log: next, reusing: AttendanceHistory(log: first))
        let rebuilt = AttendanceHistory(log: next)
        XCTAssertEqual(history.months.map(\.days), rebuilt.months.map(\.days))
        XCTAssertNil(history.summaries["2025-12-30"])
        XCTAssertEqual(history.summaries["2025-12-31"]?.periods.first?.id, .evening)
        for query in ["12月31日", "2026-01", "星期 四", "12-30", "周日"] {
            XCTAssertEqual(history.search(query).map(\.days), rebuilt.search(query).map(\.days))
        }
        let restored = AttendanceHistory(log: first, reusing: history)
        XCTAssertEqual(restored.dayCount, 3)
        XCTAssertEqual(restored.summaries["2025-12-31"]?.periods.first?.id, .morning)
    }
}
