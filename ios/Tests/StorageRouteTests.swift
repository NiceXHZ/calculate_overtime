import XCTest
@testable import OvertimeCore

final class StorageRouteTests: XCTestCase {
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
