import XCTest

final class ReportSharingTests: XCTestCase {
    @MainActor
    func testMonthlyReportOpensImagePreviewWithSaveAndShareActions() {
        let app = XCUIApplication()
        app.launch()
        let statisticsTab = app.tabBars.buttons["统计"].firstMatch
        XCTAssertTrue(statisticsTab.waitForExistence(timeout: 15))
        statisticsTab.tap()

        let actions = app.buttons["report-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        actions.tap()

        let shareReport = app.buttons["share-monthly-report"]
        XCTAssertTrue(shareReport.waitForExistence(timeout: 10))
        XCTAssertTrue(shareReport.isEnabled)
        shareReport.tap()

        let image = app.images["monthly-report-image"]
        XCTAssertTrue(image.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["save-report-to-photos"].exists)
        XCTAssertTrue(app.buttons["share-report-to-apps"].exists)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "monthly-report-preview"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension ReportSharingTests {
    @MainActor
    func testRecordDeletionConfirmsBelowItsOwnRow() {
        let app = XCUIApplication()
        app.launch()
        let record = app.buttons["记录打卡"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 15))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: record)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        record.tap()
        let detail = app.buttons["管理今日记录"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 10))
        detail.tap()

        let delete = app.buttons["punch-delete-button"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.tap()
        let confirm = app.buttons["confirm-inline-delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(confirm.frame.midY, delete.frame.maxY)
        XCTAssertLessThan(confirm.frame.midY - delete.frame.maxY, 100)
    }
}
