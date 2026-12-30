import Foundation
import XCTest
@testable import OvertimeCore

final class StoreTests: XCTestCase {
    func testFreshStoreLoadsEmptyAndCreatesFileOnFirstPunch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let file = directory.appendingPathComponent("attendance.json")
        let date = try XCTUnwrap(WorkTime.start("2026-12-04"))

        XCTAssertEqual(try store.load(), AttendanceLog())
        XCTAssertEqual(try store.widgetSnapshot().log, AttendanceLog())
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertThrowsError(try store.merge(contentsOf: directory.appendingPathComponent("missing-backup.json")))

        XCTAssertTrue(try store.clockIn(at: date))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(try store.load().entries(on: "2026-12-04"), [date])
    }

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

    func testMutationReturnsTheSavedSnapshotAndReportsNoChangeForDuplicate() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let date = try XCTUnwrap(WorkTime.start("2026-12-04"))
        let saved = try store.recordClockIn(at: date)
        XCTAssertTrue(saved.changed)
        XCTAssertEqual(saved.log, try store.load())
        let duplicate = try store.recordClockIn(at: date.addingTimeInterval(1))
        XCTAssertFalse(duplicate.changed)
        XCTAssertEqual(duplicate.log, saved.log)

        let exported = try saved.log.encoded()
        let merged = try store.merge(exported)
        XCTAssertFalse(merged.changed)
        XCTAssertEqual(merged.log, saved.log)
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

    func testBackupRejectsTimestampWithMatchingDayInPriorEra() throws {
        let date = try XCTUnwrap(WorkTime.calendar.date(from: DateComponents(
            era: 0, year: 2026, month: 12, day: 4, hour: 12
        )))
        let raw = Data("""
        {"2026-12-04":{"entries":[\(WorkTime.milliseconds(date))]}}
        """.utf8)
        XCTAssertThrowsError(try AttendanceLog(data: raw))
    }

    func testFileImportAcceptsExactByteLimitAndRejectsOneByteMore() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = AttendanceStore(directory: directory)
        let file = directory.appendingPathComponent("backup.json")
        var backup = Data(#"{"2026-12-04":{"entries":["2026-12-04T18:30:00+08:00"]}}"#.utf8)
        backup.append(Data(repeating: 0x20, count: AttendanceLog.maxBytes - backup.count))
        try backup.write(to: file)

        let saved = try store.merge(contentsOf: file)
        XCTAssertTrue(saved.changed)
        XCTAssertEqual(saved.log.entries(on: "2026-12-04").count, 1)

        backup.append(0x20)
        try backup.write(to: file)
        XCTAssertThrowsError(try store.merge(contentsOf: file)) { error in
            guard case AttendanceError.tooLarge = error else {
                return XCTFail("Expected size limit error, got \(error)")
            }
        }
        XCTAssertEqual(try store.load(), saved.log)
    }

    func testOversizedLocalRecordsAreRejectedWithoutChangingTheFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("attendance.json")
        let oversized = Data(repeating: 0x20, count: AttendanceLog.maxBytes + 1)
        try oversized.write(to: file)

        XCTAssertThrowsError(try AttendanceStore(directory: directory).load()) { error in
            guard case AttendanceError.tooLarge = error else {
                return XCTFail("Expected size limit error, got \(error)")
            }
        }
        XCTAssertEqual(try Data(contentsOf: file), oversized)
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

    func testDeletionSnapshotKeepsSurvivingRowIdentities() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let key = "2026-12-03"
        let backup = Data(#"{"2026-12-03":{"entries":["2026-12-03T09:00:00+08:00","2026-12-03T12:00:00+08:00","2026-12-03T12:00:00+08:00","2026-12-03T19:00:00+08:00"]}}"#.utf8)
        try store.merge(backup)
        let original = try store.load().rows(on: key)
        let result = try store.remove(original[2].time)
        XCTAssertTrue(result.changed)
        XCTAssertEqual(result.log.rows(on: key).map(\.id), [original[0].id, original[1].id, original[3].id])
        XCTAssertEqual(try store.load(), result.log)
        let next = try store.remove(original[0].time)
        XCTAssertTrue(next.changed)
        XCTAssertEqual(next.log.rows(on: key).map(\.id), [original[1].id, original[3].id])
    }

    func testWidgetStoresExplicitSuccessAndDuplicateFeedback() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        let date = ISO8601DateFormatter().date(from: "2026-12-03T16:00:00Z")!
        try store.recordFromWidget(at: date)
        let recorded = try store.widgetSnapshot()
        XCTAssertEqual(recorded.feedback?.kind, .recorded)
        XCTAssertEqual(recorded.log?.entries(on: "2026-12-04"), [date])
        try store.recordFromWidget(at: date.addingTimeInterval(1))
        XCTAssertEqual(try store.widgetSnapshot().feedback?.kind, .duplicate)
        XCTAssertEqual(try store.load().entries(on: "2026-12-04"), [date])
    }

    func testWidgetStoresFailureWhenAttendanceCannotBeRead() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let corruptData = Data("not JSON".utf8)
        let file = directory.appendingPathComponent("attendance.json")
        try corruptData.write(to: file)
        try store.recordFromWidget(at: .now)
        XCTAssertEqual(try store.widgetSnapshot().feedback?.kind, .failed)
        XCTAssertEqual(try Data(contentsOf: file), corruptData)
    }

    func testClockInJustBeforeRoundedMidnightRemainsReadable() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AttendanceStore(directory: dir)
        let midnight = try XCTUnwrap(WorkTime.start("2026-12-05"))
        XCTAssertTrue(try store.clockIn(at: midnight.addingTimeInterval(-0.00025)))
        let log = try store.load()
        XCTAssertEqual(log.entries(on: "2026-12-05"), [midnight])
        XCTAssertTrue(log.entries(on: "2026-12-04").isEmpty)
    }

    func testRecoverPriorVersionMidnightRecordFromLocalStoreOnly() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = AttendanceStore(directory: dir)
        let midnight = try XCTUnwrap(WorkTime.start("2026-12-05"))
        let value = WorkTime.milliseconds(midnight)
        let data = Data(#"{"2026-12-04":{"entries":[\#(value)],"note":"保留"},"2026-12-05":{"entries":[\#(value)]}}"#.utf8)
        XCTAssertThrowsError(try AttendanceLog(data: data))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appendingPathComponent("attendance.json"))
        let recovered = try store.load()
        XCTAssertEqual(recovered.entries(on: "2026-12-05"), [midnight, midnight])
        XCTAssertTrue(String(decoding: try recovered.encoded(), as: UTF8.self).contains("保留"))
        XCTAssertEqual(try AttendanceLog(data: recovered.encoded()), recovered)
    }

    func testHolidayNoticeRejectsUnpublishedEmptyYearAndMalformedDates() throws {
        XCTAssertNil(HolidayNotice(data: Data(#"{"year":2027,"days":[]}"#.utf8), year: 2027))
        XCTAssertNil(HolidayNotice(data: Data(#"{"year":2027,"days":[{"date":"2027-02-30","isOffDay":true}]}"#.utf8), year: 2027))
    }

    func testFollowingNoticeOnlyOverlaysRelevantDecemberDays() throws {
        let current = try XCTUnwrap(HolidayNotice(data: Data(#"{"year":2026,"days":[{"date":"2026-12-31","isOffDay":false},{"date":"2026-10-01","isOffDay":true}]}"#.utf8), year: 2026))
        let next = try XCTUnwrap(HolidayNotice(data: Data(#"{"year":2027,"days":[{"date":"2026-12-31","isOffDay":true},{"date":"2027-01-01","isOffDay":true}]}"#.utf8), year: 2027))
        XCTAssertEqual(current.overrides(following: next), ["2026-10-01": true, "2026-12-31": true])
        XCTAssertEqual(next.overrides(following: nil), ["2027-01-01": true])
    }

    func testBackupRejectsInvalidTimezoneOffsets() {
        for offset in ["+08:99", "+24:00", "-08:75"] {
            let data = Data(#"{"2026-12-04":{"entries":"2026-12-04T12:00:00\#(offset)"}}"#.utf8)
            XCTAssertThrowsError(try AttendanceLog(data: data))
        }
    }

    func testOldestAcceptedISOTimestampCanRoundTripThroughBackup() throws {
        let data = Data(#"{"0001-01-01":{"entries":"0001-01-01T00:00:00+08:00"}}"#.utf8)
        let log = try AttendanceLog(data: data)
        XCTAssertEqual(try AttendanceLog(data: log.encoded()), log)
    }

    func testHistoricalShanghaiCutoffFollowsLocalWallClockAcrossDST() throws {
        for key in ["1991-04-14", "1991-09-15"] {
            let offset = key == "1991-04-14" ? "+09:00" : "+08:00"
            let data = Data(#"{"\#(key)":{"entries":"\#(key)T18:30:00\#(offset)"}}"#.utf8)
            let log = try AttendanceLog(data: data)
            XCTAssertEqual(log.overtime(on: key, cutoff: 17 * 60 + 30, holiday: false), 3600)
        }
    }

    func testMigrationDoesNotReinstatePunchesDeletedFromSharedStore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let local = AttendanceStore(directory: dir.appendingPathComponent("local"))
        let shared = AttendanceStore(directory: dir.appendingPathComponent("group"))
        let time = try XCTUnwrap(WorkTime.start("2026-12-04"))
        XCTAssertTrue(try local.clockIn(at: time))
        try local.migrateRecords(into: shared)
        XCTAssertTrue(try shared.load().contains(time))
        XCTAssertTrue(try shared.remove(time).changed)
        try local.migrateRecords(into: shared)
        XCTAssertFalse(try shared.load().contains(time))
        let fallback = time.addingTimeInterval(60)
        XCTAssertTrue(try local.clockIn(at: fallback))
        try local.migrateRecords(into: shared)
        XCTAssertTrue(try shared.load().contains(fallback))
        XCTAssertFalse(try shared.load().contains(time))
    }

    func testDetailTimeAlwaysShowsMilliseconds() throws {
        let date = try XCTUnwrap(WorkTime.start("2026-12-04"))
            .addingTimeInterval(9 * 3600 + 5 * 60 + 7)
        XCTAssertEqual(WorkTime.detailTime(date), "09:05:07.000")
        XCTAssertEqual(WorkTime.detailTime(WorkTime.date(WorkTime.milliseconds(date) + 259)), "09:05:07.259")
        XCTAssertEqual(WorkTime.time(date), "上午 09:05")
        XCTAssertEqual(WorkTime.time(date.addingTimeInterval(12 * 3600)), "晚上 09:05")
        XCTAssertEqual(WorkTime.time(date.addingTimeInterval(-9 * 3600)), "凌晨 12:05")
        XCTAssertEqual(WorkTime.time(date.addingTimeInterval(3 * 3600)), "中午 12:05")
        XCTAssertEqual(WorkTime.time(date.addingTimeInterval(6 * 3600)), "下午 03:05")
        XCTAssertEqual(WorkTime.timeOfDay(minutes: 17 * 60 + 30), "下午 05:30")
        XCTAssertEqual(WorkTime.timeRange(from: date, through: date.addingTimeInterval(11 * 3600)),
                       "上午 09:05 – 晚上 08:05")
        XCTAssertEqual(WorkTime.timeRange(from: date, through: date.addingTimeInterval(3600)),
                       "上午 09:05 – 10:05")
    }

    func testPunchPeriodsUseBeijingTime() throws {
        let parser = ISO8601DateFormatter()
        let checks: [(String, PunchPeriod)] = [
            ("2026-12-03T16:00:00Z", .overnight), ("2026-12-03T22:00:00Z", .morning),
            ("2026-12-04T04:00:00Z", .noon), ("2026-12-04T06:00:00Z", .afternoon),
            ("2026-12-04T10:00:00Z", .evening)
        ]
        for (text, expected) in checks {
            XCTAssertEqual(PunchPeriod(time: try XCTUnwrap(parser.date(from: text))), expected)
        }
    }

    func testPunchGroupsKeepAllPeriodsInChronologicalOrderWithTheirOwnTimes() throws {
        let day = "2026-12-04"
        let log = try AttendanceLog(data: Data(#"{"2026-12-04":{"entries":["2026-12-04T19:00:00+08:00","2026-12-04T00:30:00+08:00","2026-12-04T12:05:00+08:00","2026-12-04T09:00:00+08:00","2026-12-04T15:20:00+08:00","2026-12-04T11:30:00+08:00"]}}"#.utf8))
        let groups = PunchPeriod.groups(in: log.rows(on: day))
        XCTAssertEqual(groups.map(\.id), [.overnight, .morning, .noon, .afternoon, .evening])
        XCTAssertEqual(groups.map { $0.rows.count }, [1, 2, 1, 1, 1])
        XCTAssertEqual(groups.map(\.timeRange), ["12:30", "09:00 – 11:30", "12:05", "03:20", "07:00"])
    }

    func testHistoryBrowsesRecordedMonthsAndSearchesAcrossYears() throws {
        let raw = #"{"2025-10-01":{"entries":["2025-10-01T09:00:00+08:00"]},"2026-04-10":{"entries":["2026-04-10T09:00:00+08:00"]},"2026-07-07":{"entries":[]},"2026-11-14":{"entries":["2026-11-14T09:00:00+08:00"]},"2026-11-19":{"entries":["2026-11-19T09:00:00+08:00"]}}"#
        let history = AttendanceHistory(log: try AttendanceLog(data: Data(raw.utf8)))
        let april = try XCTUnwrap(WorkTime.start("2026-04-15"))
        let july = try XCTUnwrap(WorkTime.start("2026-07-15"))
        XCTAssertEqual(history.months.map(\.id), ["2026-11", "2026-04", "2025-10"])
        XCTAssertEqual(history.dayCount, 4)
        XCTAssertEqual(history.defaultMonth(at: april)?.id, "2026-04")
        XCTAssertEqual(history.defaultMonth(at: july)?.id, "2026-04")
        XCTAssertEqual(history.months.first?.days, ["2026-11-19", "2026-11-14"])
        XCTAssertEqual(history.filtered { $0.hasSuffix("-10") }.map(\.id), ["2026-04"])
        XCTAssertEqual(history.filtered { $0.hasSuffix("-01") }.first?.days, ["2025-10-01"])
        XCTAssertNil(AttendanceHistory(log: AttendanceLog()).defaultMonth(at: april))
        let summary = try XCTUnwrap(history.summaries["2026-04-10"])
        XCTAssertEqual(summary.dateLabel, "04月10日 周五")
        XCTAssertEqual(summary.weekdayLabel, "周五")
        XCTAssertFalse(summary.isRestDay(holiday: nil))
        XCTAssertTrue(summary.isRestDay(holiday: true))
        let saturday = try XCTUnwrap(history.summaries["2026-11-14"])
        XCTAssertEqual(saturday.weekdayLabel, "周六")
        XCTAssertTrue(saturday.isRestDay(holiday: nil))
        XCTAssertFalse(saturday.isRestDay(holiday: false))
        for query in ["2026-04", "4月10日", "04月10日", "2026年4月10日", "星期五", "周五", "04月10日 周五"] {
            XCTAssertTrue(history.search(query).contains { $0.days.contains("2026-04-10") }, query)
        }
        XCTAssertTrue(history.search("04月11日").isEmpty)
    }

    func testHistorySummarizesLongDayAndPreservesDuplicateCounts() throws {
        let date = try XCTUnwrap(WorkTime.start("2026-12-04"))
        let start = WorkTime.milliseconds(date)
        let morning = start + 9 * 3_600_000
        let afternoon = start + 15 * 3_600_000
        let times = [start, start, morning] + (0..<250).map { afternoon + Int64($0 * 1000) }
        let data = try JSONEncoder().encode(["2026-12-04": ["entries": Array(times.reversed())]])
        let log = try AttendanceLog(data: data)
        let key = "2026-12-04"
        let details = DayDetailRows(timestamps: log.timestamps(on: key))
        XCTAssertEqual(details.sections.map(\.id), [.overnight, .morning, .afternoon])
        XCTAssertEqual(details.sections.map(\.punchCount), [2, 1, 250])
        XCTAssertEqual(details.sections.first?.rows.map(\.id), [start])
        XCTAssertEqual(details.sections.first?.rows.first?.label, "12:00:00.000")
        XCTAssertEqual(details.sections.last?.rows.last?.id, afternoon + 249_000)
        let summary = try XCTUnwrap(AttendanceHistory(log: log).summaries[key])
        XCTAssertEqual(summary.count, 253)
        XCTAssertEqual(summary.periods.map(\.id), [.overnight, .morning, .afternoon])
        XCTAssertEqual(summary.periods.map(\.count), [2, 1, 250])
        XCTAssertEqual(summary.periods.map(\.timeRange), ["12:00", "09:00", "03:00 – 03:04"])

        var updated = log
        XCTAssertTrue(updated.remove(date))
        let after = try XCTUnwrap(AttendanceHistory(log: updated).summaries[key])
        XCTAssertEqual(after.count, 252)
        XCTAssertEqual(after.periods.first?.count, 1)
        let updatedDetails = DayDetailRows(timestamps: updated.timestamps(on: key))
        XCTAssertEqual(updatedDetails.sections.first?.rows.map(\.id), [start])
        XCTAssertEqual(updatedDetails.sections.first?.rows.first?.count, 1)
    }

    func testMonthlyReportUsesOneSetOfTotalsForCalendarWeeksAndCSV() throws {
        let log = try AttendanceLog(data: Data(#"{"2026-12-04":{"entries":["2026-12-04T09:00:00+08:00","2026-12-04T18:30:00+08:00"]},"2026-12-05":{"entries":["2026-12-05T09:00:00+08:00","2026-12-05T11:00:00+08:00"]},"2027-01-01":{"entries":[]}}"#.utf8))
        let first = try XCTUnwrap(WorkTime.start("2026-12-01"))
        let report = MonthlyReport(month: first, todayKey: "2026-12-04", log: log, cutoff: 1050, holidays: ["2026-12-05": true])
        XCTAssertEqual(report.days.count, 31)
        XCTAssertEqual(report.recordedDayCount, 2)
        XCTAssertEqual(report.totalSeconds, 10800)
        XCTAssertEqual(report.weekTotals.reduce(0, +), report.totalSeconds)
        XCTAssertEqual(report.busiest?.key, "2026-12-05")
        XCTAssertEqual(report.csvRows, ["2026-12-04,2,3600", "2026-12-05,2,7200"])
        XCTAssertEqual(report.days.filter(\.isToday).map(\.key), ["2026-12-04"])
    }

    func testHolidayOverrideAndWorkdayCutoff() throws {
        let raw = Data(#"{"2026-12-04":{"entries":["2026-12-04T09:00:00+08:00","2026-12-04T18:30:00+08:00"]}}"#.utf8)
        let log = try AttendanceLog(data: raw)
        XCTAssertEqual(log.overtime(on: "2026-12-04", cutoff: 17 * 60 + 30, holiday: nil), 3600)
        XCTAssertEqual(log.overtime(on: "2026-12-04", cutoff: 17 * 60 + 30, holiday: true), 34200)
    }
}
