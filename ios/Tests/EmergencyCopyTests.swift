import Foundation
import XCTest
@testable import OvertimeCore

final class EmergencyCopyTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var store: AttendanceStore { AttendanceStore(directory: root.appendingPathComponent("Group")) }
    private var documents: URL { root.appendingPathComponent("Documents") }
    private var copy: URL { documents.appendingPathComponent("overtime_log.json") }
    private var legacy: URL { documents.appendingPathComponent("attendance.json") }
    private let day = "2025-09-10"
    private var time: Date { WorkTime.start(day)!.addingTimeInterval(9 * 3600) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @discardableResult
    private func sync(_ log: AttendanceLog) throws -> Bool {
        try store.syncEmergencyCopy(to: copy, matching: log, route: .shared("test"))
    }

    private func check(_ log: AttendanceLog, first: Bool = true) throws -> Bool {
        try store.syncPublicCopy(in: documents, matching: log, route: .local,
                                 firstCheck: first, protectExisting: false)
    }

    func testFreshInstallAndUpgradeOnlyChangePublicName() throws {
        let log = try store.add(time).log
        let original = try store.rawData()
        XCTAssertFalse(try check(log))
        XCTAssertEqual(try Data(contentsOf: copy), original)
        try FileManager.default.moveItem(at: copy, to: legacy)
        XCTAssertFalse(try check(log))
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacy.path))
        XCTAssertEqual(try Data(contentsOf: copy), original)
        XCTAssertEqual(try store.rawData(), original)
        XCTAssertThrowsError(try store.restoreLatest())
    }

    func testInterruptedMigrationWithIdenticalFilesCanResume() throws {
        let log = try store.add(time).log
        let data = try log.encoded()
        try data.write(to: legacy)
        try data.write(to: copy)
        XCTAssertFalse(try check(log))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: documents.path), ["overtime_log.json"])
        XCTAssertEqual(try Data(contentsOf: copy), data)
    }

    func testChangedLegacyIsPreservedWithoutImportingIt() throws {
        let log = try store.add(time).log
        let edited = try store.add(time.addingTimeInterval(60)).log.encoded()
        XCTAssertTrue(try store.remove(time.addingTimeInterval(60)).changed)
        try edited.write(to: legacy)
        XCTAssertTrue(try check(log))
        XCTAssertEqual(try store.load(), log)
        XCTAssertEqual(try Data(contentsOf: copy), try log.encoded())
        let next = try store.add(time.addingTimeInterval(120)).log
        XCTAssertTrue(try check(next, first: false))
        XCTAssertEqual(try Data(contentsOf: legacy), edited)
        XCTAssertEqual(try Data(contentsOf: copy), try next.encoded())
    }

    func testConflictingNewNameMustNotBeOverwrittenOnFirstCheck() throws {
        let log = try store.add(time).log
        let external = Data("external".utf8)
        try external.write(to: copy)
        XCTAssertThrowsError(try check(log))
        try log.encoded().write(to: legacy)
        XCTAssertThrowsError(try check(log))
        XCTAssertEqual(try Data(contentsOf: legacy), try log.encoded())
        XCTAssertEqual(try Data(contentsOf: copy), external)
        try FileManager.default.removeItem(at: copy)
        XCTAssertFalse(try check(log))
        try external.write(to: copy)
        XCTAssertFalse(try check(log, first: false))
        XCTAssertEqual(try Data(contentsOf: copy), try log.encoded())
    }

    func testFailedOrStaleMigrationPreservesLegacyAndMain() throws {
        let log = try store.add(time).log
        try log.encoded().write(to: legacy)
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: false)
        XCTAssertThrowsError(try check(log))
        try FileManager.default.removeItem(at: copy)
        let next = try store.add(time.addingTimeInterval(60)).log
        XCTAssertThrowsError(try check(log))
        XCTAssertThrowsError(try store.syncPublicCopy(in: documents, matching: next, route: .disconnected,
                                                       firstCheck: true, protectExisting: false))
        XCTAssertEqual(try Data(contentsOf: legacy), try log.encoded())
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(try store.load(), next)
    }

    func testLegacyDirectoryIsUntouchedAndCannotBlockNewBackups() throws {
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: false)
        let marker = legacy.appendingPathComponent("keep")
        try Data("untouched".utf8).write(to: marker)
        XCTAssertTrue(try check(store.add(time).log))
        let updated = try store.add(time.addingTimeInterval(120)).log
        XCTAssertTrue(try check(updated, first: false))
        XCTAssertEqual(try Data(contentsOf: marker), Data("untouched".utf8))
        XCTAssertEqual(try Data(contentsOf: copy), try updated.encoded())
    }

    func testPublicMigrationCannotRemovePrivateDatabase() throws {
        let log = try store.add(time).log
        XCTAssertThrowsError(try store.syncPublicCopy(in: store.directory, matching: log, route: .local,
                                                       firstCheck: true, protectExisting: false))
        XCTAssertEqual(try store.load(), log)
    }

    func testEmptyPrimaryDoesNotHideLegacyData() throws {
        let log = try store.add(time).log
        try log.encoded().write(to: legacy)
        let other = AttendanceStore(directory: root.appendingPathComponent("Other"))
        XCTAssertThrowsError(try other.syncPublicCopy(in: documents, matching: other.load(), route: .local,
                                                       firstCheck: true, protectExisting: false))
        XCTAssertEqual(try Data(contentsOf: legacy), try log.encoded())
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testMigrationThenFirstLaunchAndExternalEdits() throws {
        let local = AttendanceStore(directory: root.appendingPathComponent("Private"))
        let original = try local.add(time).log
        try local.migrateRecords(into: store)
        XCTAssertTrue(try sync(store.load()))
        XCTAssertFalse(try sync(original))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: documents.path), ["overtime_log.json"])
        try FileManager.default.removeItem(at: copy)
        XCTAssertTrue(try sync(original))
        try Data("{}".utf8).write(to: copy)
        XCTAssertTrue(try sync(store.load()))
        XCTAssertEqual(try Data(contentsOf: copy), try original.encoded())
        XCTAssertEqual(try store.load(), original)
    }

    func testWidgetThenForegroundAndOutOfOrderRefresh() throws {
        let earlier = try store.add(time).log
        try sync(earlier)
        _ = try store.recordFromWidget(at: time.addingTimeInterval(3600))
        XCTAssertEqual(try AttendanceLog(data: Data(contentsOf: copy)), earlier)
        let latest = try store.load()
        XCTAssertEqual(latest.entryCount(on: day), 2)
        try sync(latest)
        XCTAssertThrowsError(try sync(earlier))
        XCTAssertEqual(try AttendanceLog(data: Data(contentsOf: copy)), latest)
    }

    func testCopyFailureDoesNotUndoPunchAndRetryWorks() throws {
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: false)
        let result = try store.recordClockIn(at: time)
        XCTAssertThrowsError(try sync(result.log))
        XCTAssertEqual(try store.load(), result.log)
        try FileManager.default.removeItem(at: copy)
        XCTAssertTrue(try sync(store.load()))
        XCTAssertEqual(try Data(contentsOf: copy), try store.rawData())
    }

    func testDisconnectedMissingAndInvalidSourcesPreserveCopy() throws {
        let original = try store.add(time).log
        try sync(original)
        let other = AttendanceStore(directory: root.appendingPathComponent("Other"))
        let disconnected = StorageRoute(previousGroup: "test", availableGroup: nil)
        XCTAssertThrowsError(try other.syncEmergencyCopy(to: copy, matching: other.load(), route: disconnected))
        XCTAssertThrowsError(try other.syncEmergencyCopy(to: copy, matching: other.load(), route: .local))
        try Data("broken".utf8).write(to: other.directory.appendingPathComponent("attendance.json"))
        XCTAssertThrowsError(try other.migrateRecords(into: store))
        XCTAssertThrowsError(try other.syncEmergencyCopy(to: copy, matching: original, route: .local))
        XCTAssertEqual(try Data(contentsOf: copy), try original.encoded())
    }

    func testExplicitEmptyRestoreDiffersFromMissingPrimary() throws {
        try sync(store.add(time).log)
        let replacement = root.appendingPathComponent("empty.json")
        try Data("{}".utf8).write(to: replacement)
        let restored = try store.restore(contentsOf: replacement)
        XCTAssertTrue(restored.changed)
        XCTAssertTrue(try sync(restored.log))
        XCTAssertEqual(try Data(contentsOf: copy), Data("{}".utf8))
    }

    func testMergeDeleteRestoreAndExplicitImport() throws {
        try sync(store.load())
        let first = try store.add(time).log
        try sync(first)
        let input = Data(#"{"2025-09-11":{"entries":["2025-09-11T19:00:00+08:00","2025-09-11T19:00:00+08:00"],"note":"保留"}}"#.utf8)
        let merged = try store.merge(input).log
        try sync(merged)
        XCTAssertEqual(try AttendanceLog(data: Data(contentsOf: copy)), merged)
        XCTAssertEqual(merged.entryCount(on: "2025-09-11"), 2)
        XCTAssertFalse(try store.merge(contentsOf: copy).changed)
        try sync(store.remove(time).log)
        XCTAssertEqual(try Data(contentsOf: copy), try store.rawData())
        try sync(store.restoreLatest().log)
        XCTAssertEqual(try AttendanceLog(data: Data(contentsOf: copy)), merged)
        let replacement = root.appendingPathComponent("incoming.json")
        try first.encoded().write(to: replacement)
        try sync(store.restore(contentsOf: replacement).log)
        try sync(store.remove(time).log)
        XCTAssertNil(try AttendanceLog(data: Data(contentsOf: copy)).latest)
    }

    func testLegacyPrimaryUsesCanonicalCopyWithoutRewritingSourceOrRotatingBackups() throws {
        _ = try store.load()
        let file = store.directory.appendingPathComponent("attendance.json")
        let legacy = Data(#"{"2025-09-10":{"entries":"2025-09-10T09:00:00+08:00","note":"旧记录"}}"#.utf8)
        try legacy.write(to: file)
        let snapshot = try store.load()
        XCTAssertTrue(try sync(snapshot))
        XCTAssertFalse(try sync(snapshot))
        XCTAssertEqual(try Data(contentsOf: copy), try snapshot.encoded())
        XCTAssertEqual(try Data(contentsOf: file), legacy)
        XCTAssertThrowsError(try store.restoreLatest())
    }

    func testEmptyContainerDoesNotErasePreviousCopy() throws {
        let original = try store.add(time).log
        try sync(original)
        let other = AttendanceStore(directory: root.appendingPathComponent("Other"))
        _ = try other.load()
        try Data("{}".utf8).write(to: other.directory.appendingPathComponent("attendance.json"))
        XCTAssertThrowsError(try other.syncEmergencyCopy(to: copy, matching: other.load(), route: .local))
        XCTAssertEqual(try Data(contentsOf: copy), try original.encoded())
    }

    func testDanglingLinkIsNotReplaced() throws {
        let log = try store.add(time).log
        let missing = root.appendingPathComponent("missing")
        try FileManager.default.createSymbolicLink(at: copy, withDestinationURL: missing)
        XCTAssertThrowsError(try sync(log))
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: copy.path), missing.path)
    }

    func testSwitchPreservesPriorFileEvenAfterNewPunchUntilMoved() throws {
        let original = try store.add(time).log
        try sync(original)
        let other = AttendanceStore(directory: root.appendingPathComponent("Other"))
        let new = try other.add(time.addingTimeInterval(3600)).log
        XCTAssertThrowsError(try other.syncEmergencyCopy(to: copy, matching: new, route: .local,
                                                          protectExisting: true)) { error in
            guard case AttendanceStore.CopyError.preserveExisting = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
        XCTAssertEqual(try Data(contentsOf: copy), try original.encoded())
        let saved = root.appendingPathComponent("prior.json")
        try FileManager.default.moveItem(at: copy, to: saved)
        XCTAssertTrue(try other.syncEmergencyCopy(to: copy, matching: new, route: .local, protectExisting: true))
        XCTAssertEqual(try Data(contentsOf: copy), try new.encoded())
        let combined = try other.merge(contentsOf: saved).log
        XCTAssertEqual(combined.entryCount(on: day), 2)
        XCTAssertEqual(try Data(contentsOf: saved), try original.encoded())
    }

    func testSameLengthExternalChangeAndCorruptCopyAreRepaired() throws {
        let original = try store.add(time).log
        try sync(original)
        let altered = try AttendanceLog(data: Data(#"{"2025-09-10":{"entries":[1757466000001]}}"#.utf8))
        let edited = try altered.encoded()
        XCTAssertEqual(edited.count, try original.encoded().count)
        for data in [edited, Data("broken".utf8)] {
            try data.write(to: copy)
            XCTAssertTrue(try sync(original))
            XCTAssertEqual(try Data(contentsOf: copy), try original.encoded())
            XCTAssertEqual(try store.load(), original)
        }
    }

    #if os(Linux) || os(macOS)
    func testReadOnlyDocumentsDoesNotLosePreviousCopyOrBlockNextPunch() throws {
        let initial = try store.add(time).log
        try sync(initial)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: documents.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: documents.path) }
        guard !FileManager.default.isWritableFile(atPath: documents.path) else { return }
        let updated = try store.add(time.addingTimeInterval(10)).log
        XCTAssertThrowsError(try sync(updated))
        XCTAssertEqual(try Data(contentsOf: copy), try initial.encoded())
        XCTAssertEqual(try store.load(), updated)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: documents.path)
        try sync(updated)
        XCTAssertEqual(try Data(contentsOf: copy), try updated.encoded())
    }
    #endif
}
