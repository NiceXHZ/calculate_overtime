import XCTest

private func tab(_ index: Int, label: String, in app: XCUIApplication) -> XCUIElement {
    let bar = app.tabBars.firstMatch
    XCTAssertTrue(bar.waitForExistence(timeout: 15))
    let labeled = bar.descendants(matching: .any)[label].firstMatch
    if labeled.waitForExistence(timeout: 5) { return labeled }
    print("Tab bar hierarchy:\n\(bar.debugDescription)")
    return bar.buttons.element(boundBy: index)
}

final class ReportSharingTests: XCTestCase {
    @MainActor
    func testMonthlyReportOpensImagePreviewWithSaveAndShareActions() {
        let app = XCUIApplication()
        app.launch()
        let statisticsTab = tab(2, label: "统计", in: app)
        XCTAssertTrue(statisticsTab.waitForExistence(timeout: 15))
        statisticsTab.tap()

        let actions = app.buttons["report-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["这一月的节奏"].waitForExistence(timeout: 10))
        let statistics = XCTAttachment(screenshot: app.screenshot())
        statistics.name = "statistics-light"
        statistics.lifetime = .keepAlways
        add(statistics)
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
    func testRecordTabOpensCompactPunchEditor() {
        let app = XCUIApplication()
        app.launch()
        let recordsTab = tab(1, label: "记录", in: app)
        XCTAssertTrue(recordsTab.waitForExistence(timeout: 15))
        recordsTab.tap()

        let addPunch = app.buttons["补录"].firstMatch
        XCTAssertTrue(addPunch.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: addPunch)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        addPunch.tap()

        let cancel = app.buttons["entry-editor-cancel"]
        let save = app.buttons["entry-editor-save"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        XCTAssertTrue(save.isHittable)
        let date = app.descendants(matching: .any)["entry-editor-date"].firstMatch
        let time = app.descendants(matching: .any)["entry-editor-time"].firstMatch
        XCTAssertTrue(date.exists)
        XCTAssertTrue(time.exists)
        XCTAssertGreaterThan(cancel.frame.minY, app.frame.height * 0.55)
        XCTAssertGreaterThan(time.frame.maxY, app.frame.height * 0.84)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "compact-punch-editor"
        attachment.lifetime = .keepAlways
        add(attachment)
        cancel.tap()
        XCTAssertFalse(cancel.exists)
    }

    @MainActor
    func testRecordDeletionUsesStableConfirmation() {
        let app = XCUIApplication()
        app.launch()
        let record = app.buttons["记录打卡"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 15))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: record)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "today-light"
        home.lifetime = .keepAlways
        add(home)
        record.tap()
        XCTAssertTrue(app.buttons["管理今日记录"].firstMatch.waitForExistence(timeout: 10))

        let recordsTab = tab(1, label: "记录", in: app)
        XCTAssertTrue(recordsTab.waitForExistence(timeout: 10))
        recordsTab.tap()
        let day = app.buttons["day-record-row"].firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 10))
        XCTAssertTrue(["凌晨", "上午", "中午", "下午", "晚上"].contains { day.label.contains($0) })
        let records = XCTAttachment(screenshot: app.screenshot())
        records.name = "record-period-summary"
        records.lifetime = .keepAlways
        add(records)
        day.tap()

        let delete = app.buttons["punch-delete-button"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        XCTAssertTrue(delete.isHittable, "The first punch must be reachable without scrolling")
        XCTAssertLessThan(delete.frame.maxY, app.frame.maxY - 8)
        XCTAssertTrue(["凌晨", "上午", "中午", "下午", "晚上"].contains { delete.label.contains($0) })
        XCTAssertTrue(delete.label.contains("."), "Punch times should show milliseconds")
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = "day-detail-periods"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        delete.tap()
        let confirm = app.buttons["confirm-inline-delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["cancel-inline-delete"].exists)
        XCTAssertTrue(delete.exists, "The punch row stays in place while confirmation floats above it")
    }
}
