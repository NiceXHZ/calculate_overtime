import XCTest
@testable import OvertimeCore

final class StorageRouteTests: XCTestCase {
    func testILoaderHostAndWidgetResolveSameAuthorizedGroupAndMigrate() throws {
        let original = "group.com.nicexhz.overtime"
        let signedID = "com.nicexhz.overtime.ABC1234567"
        let group = "group." + signedID
        func resolve(_ id: String) -> String? {
            StorageRoute.sharedGroup(altGroups: [], configured: original, bundleID: id) { $0 == group }
        }
        let host = try XCTUnwrap(resolve(signedID))
        let widget = try XCTUnwrap(resolve(signedID + ".widget"))
        XCTAssertEqual(host, group)
        XCTAssertEqual(widget, host)
        XCTAssertEqual(StorageRoute(previousGroup: original, availableGroup: host), .disconnected)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = AttendanceStore(directory: root.appendingPathComponent("private"))
        let shared = AttendanceStore(directory: root.appendingPathComponent(host))
        let time = try XCTUnwrap(WorkTime.start("2026-01-01"))
        try local.add(time)
        try shared.add(time.addingTimeInterval(60))
        try local.migrateRecords(into: shared)
        XCTAssertFalse(shared.widgetEnabled(for: widget))
        XCTAssertTrue(try shared.enableWidget(for: host))
        XCTAssertTrue(shared.widgetEnabled(for: widget))
        XCTAssertEqual(try shared.recordFromWidget(at: time.addingTimeInterval(120)), .recorded)
        XCTAssertEqual(try shared.load().entryCount(on: "2026-01-01"), 3)
    }

    func testSignedGroupFallbackRespectsExistingPriorityAndSystemAccess() {
        let id = "com.nicexhz.overtime.ABC1234567.widget"
        let configured = "group.com.nicexhz.overtime"
        func resolve(_ allowed: Set<String>) -> String? {
            StorageRoute.sharedGroup(altGroups: ["group.alt"], configured: configured,
                                     bundleID: id, isAccessible: allowed.contains)
        }
        let derived = configured + ".ABC1234567"
        XCTAssertEqual(resolve(["group.alt", configured, derived]), "group.alt")
        XCTAssertEqual(resolve([configured, derived]), configured)
        XCTAssertNil(resolve(["group." + id]))
        XCTAssertNil(resolve([]))
    }

    func testAltStoreAndSideStoreGroupOrderDoesNotSplitHostAndWidget() {
        let base = "group.com.nicexhz.overtime"
        let signed = base + ".ABC1234567"
        let extra = "group.other"
        func resolve(_ id: String, groups: [String]) -> String? {
            StorageRoute.sharedGroup(altGroups: groups, configured: base, bundleID: id) {
                [signed, extra].contains($0)
            }
        }
        XCTAssertEqual(resolve("com.nicexhz.overtime.ABC1234567", groups: [extra, signed]), signed)
        XCTAssertEqual(resolve("com.nicexhz.overtime.ABC1234567.widget", groups: [signed, extra]), signed)
        XCTAssertEqual(resolve("com.nicexhz.overtime.widget.ABC1234567", groups: [extra, signed]), signed)
        XCTAssertEqual(StorageRoute.sharedGroup(altGroups: [base, signed], configured: base,
                                                bundleID: "com.nicexhz.overtime") { _ in true }, signed)
        XCTAssertNil(StorageRoute.sharedGroup(altGroups: [extra, signed], configured: base,
                                              bundleID: "com.nicexhz.overtime") { $0 == extra })
    }

    func testOriginalGroupAndMissingWidgetPermission() {
        let group = "group.com.nicexhz.overtime"
        for id in ["com.nicexhz.overtime", "com.nicexhz.overtime.widget"] {
            XCTAssertEqual(StorageRoute.sharedGroup(altGroups: [], configured: group, bundleID: id) {
                $0 == group
            }, group)
        }
        XCTAssertNil(StorageRoute.sharedGroup(altGroups: [group], configured: group,
                                              bundleID: "com.nicexhz.overtime.widget") { _ in false })
    }

    func testWidgetWaitsForMatchingAppGroupConfirmation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AttendanceStore(directory: directory)
        XCTAssertFalse(store.widgetEnabled(for: "a"))
        XCTAssertTrue(try store.enableWidget(for: "a"))
        XCTAssertTrue(store.widgetEnabled(for: "a"))
        XCTAssertFalse(store.widgetEnabled(for: "b"))
        XCTAssertFalse(try store.enableWidget(for: "a"))
    }

    func testFreshInstallationCanUsePrivateStorage() {
        XCTAssertEqual(StorageRoute(previousGroup: nil, availableGroup: nil), .local)
        XCTAssertEqual(StorageRoute(previousGroup: nil, availableGroup: "a"), .shared("a"))
    }

    func testGroupLossOrReplacementDoesNotSilentlyForkRecords() {
        XCTAssertEqual(StorageRoute(previousGroup: "a", availableGroup: nil), .disconnected)
        XCTAssertEqual(StorageRoute(previousGroup: "a", availableGroup: "b"), .disconnected)
        XCTAssertEqual(StorageRoute(previousGroup: "a", availableGroup: "a"), .shared("a"))
    }
}
