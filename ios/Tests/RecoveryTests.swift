import Foundation
import XCTest
@testable import OvertimeCore

final class RecoveryTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var file: URL { directory.appendingPathComponent("attendance.json") }
    private var store: AttendanceStore { AttendanceStore(directory: directory) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func files(startingWith prefix: String) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func testWidgetAndAppRotateOnlyBeforeChangesAndSkipDamagedBackup() throws {
        let start = try XCTUnwrap(WorkTime.start("2026-12-04"))
        let unrelated = directory.appendingPathComponent("attendance-backup-personal.json")
        let original = Data("personal".utf8)
        try original.write(to: unrelated)
        for index in 0..<6 {
            XCTAssertTrue(try store.clockIn(at: start.addingTimeInterval(Double(index * 10))))
        }
        try store.recordFromWidget(at: start.addingTimeInterval(60))
        try store.recordFromWidget(at: start.addingTimeInterval(61))
        XCTAssertFalse(try store.merge(store.rawData()).changed)
        XCTAssertFalse(try store.remove(start.addingTimeInterval(90)).changed)
        let backups = try files(startingWith: "attendance-backup-").filter { $0 != unrelated }
        XCTAssertEqual(try backups.map { try AttendanceLog(data: Data(contentsOf: $0)).entryCount(on: "2026-12-04") },
                       [6, 5, 4, 3, 2])
        XCTAssertEqual(try Data(contentsOf: unrelated), original)
        try Data("broken".utf8).write(to: XCTUnwrap(backups.first))
        try Data("damaged".utf8).write(to: file)
        let restored = try store.restoreLatest()
        XCTAssertTrue(restored.changed)
        XCTAssertEqual(restored.log.entryCount(on: "2026-12-04"), 5)
        XCTAssertEqual(try store.load(), restored.log)
    }

    func testInvalidRecoveryCannotReplaceOriginalAndValidRecoveryPreservesRawBytes() throws {
        let damaged = Data([0xff, 0x00, 0xfe])
        try damaged.write(to: file)
        let source = directory.appendingPathComponent("import.json")
        XCTAssertThrowsError(try store.restoreLatest())
        for invalid in [Data("[]".utf8), Data(repeating: 32, count: AttendanceLog.maxBytes + 1)] {
            try invalid.write(to: source)
            XCTAssertThrowsError(try store.restore(contentsOf: source))
            XCTAssertEqual(try store.rawData(), damaged)
        }
        XCTAssertTrue(try files(startingWith: "attendance-damaged-").isEmpty)
        let valid = Data(#"{"2026-12-04":{"entries":["2026-12-04T09:00:00+08:00"],"tag":"保留"}}"#.utf8)
        try valid.write(to: source)
        XCTAssertTrue(try store.restore(contentsOf: source).changed)
        XCTAssertEqual(try store.load(), try AttendanceLog(data: valid))
        XCTAssertFalse(try store.restore(contentsOf: source).changed)
        XCTAssertEqual(try files(startingWith: "attendance-damaged-").map { try Data(contentsOf: $0) }, [damaged])
        XCTAssertTrue(try files(startingWith: "attendance-backup-").isEmpty)
    }

    func testBackupFailureLeavesOriginalAndUnexpectedDirectoryUntouched() throws {
        let start = try XCTUnwrap(WorkTime.start("2026-12-04"))
        XCTAssertTrue(try store.clockIn(at: start))
        let blocked = directory.appendingPathComponent("attendance-backup-1.json")
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: false)
        let marker = blocked.appendingPathComponent("personal.txt")
        try Data("keep".utf8).write(to: marker)
        XCTAssertThrowsError(try store.clockIn(at: start.addingTimeInterval(10)))
        XCTAssertEqual(try store.load().entries(on: "2026-12-04"), [start])
        XCTAssertEqual(try Data(contentsOf: marker), Data("keep".utf8))
    }

    func testMigrationRecoveryOnlyTargetsTheDamagedStore() throws {
        let shared = AttendanceStore(directory: directory.appendingPathComponent("shared"))
        let start = try XCTUnwrap(WorkTime.start("2026-12-04"))
        XCTAssertTrue(try shared.clockIn(at: start))
        try Data("broken".utf8).write(to: file)
        XCTAssertEqual(try store.recoveryTarget(shared: shared).directory, directory)
        XCTAssertEqual(try shared.load().entries(on: "2026-12-04"), [start])
        try Data("{}".utf8).write(to: file)
        XCTAssertThrowsError(try store.recoveryTarget(shared: shared))
        try Data("broken".utf8).write(to: shared.directory.appendingPathComponent("attendance.json"))
        XCTAssertEqual(try store.recoveryTarget(shared: shared).directory, shared.directory)
        try FileManager.default.removeItem(at: file)
        XCTAssertEqual(try store.recoveryTarget(shared: shared).directory, shared.directory)
    }

    func testRestoreCanReplaceOversizedLocalFileAndUndoHealthyReplacement() throws {
        let oversized = Data(repeating: 32, count: AttendanceLog.maxBytes + 1)
        try oversized.write(to: file)
        XCTAssertEqual(try store.rawData(), oversized)
        let source = directory.appendingPathComponent("import.json")
        try Data("{}".utf8).write(to: source)
        XCTAssertTrue(try store.restore(contentsOf: source).changed)
        XCTAssertEqual(try files(startingWith: "attendance-damaged-").map { try Data(contentsOf: $0) }, [oversized])
        let start = try XCTUnwrap(WorkTime.start("2026-12-04"))
        XCTAssertTrue(try store.clockIn(at: start))
        XCTAssertEqual(try store.restore(contentsOf: source).log, AttendanceLog())
        XCTAssertTrue(try store.restoreLatest().log.contains(start))
    }
}
