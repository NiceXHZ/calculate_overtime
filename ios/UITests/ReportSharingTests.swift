import XCTest

final class ReportSharingTests: XCTestCase {
    @MainActor
    func testMonthlyReportOpensImagePreviewWithSaveAndShareActions() {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestTab", "statistics"]
        app.launch()

        let actions = app.buttons["report-actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["这一月的节奏"].waitForExistence(timeout: 10))
        let statistics = XCTAttachment(screenshot: app.screenshot())
        statistics.name = "statistics-light"
        statistics.lifetime = .keepAlways
        add(statistics)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: actions)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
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
        app.launchArguments += ["-UITestTab", "records"]
        app.launch()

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
        XCTAssertGreaterThanOrEqual(time.frame.midY - date.frame.midY, 58)

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "compact-punch-editor"
        attachment.lifetime = .keepAlways
        add(attachment)
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.12))
        for picker in [date, time] {
            picker.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
            outside.tap()
            XCTAssertTrue(cancel.isHittable)
            XCTAssertTrue(save.isHittable)
        }
        cancel.tap()
        XCTAssertFalse(cancel.exists)
    }

    @MainActor
    func testReturnToTodayAfterDismissingRecordOutside() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-TracePunchAppearance")
        app.launch()
        let punch = app.buttons["记录打卡"].firstMatch
        let addPunch = app.buttons["补录"].firstMatch
        XCTAssertTrue(punch.waitForExistence(timeout: 15))
        let initialPunch = punch.frame
        let initialAdd = addPunch.frame
        let tabs = app.tabBars.firstMatch

        // Run the reported path first, before any control case can warm the tab.
        for path in ["outside", "no-sheet", "close"] {
            try XCTContext.runActivity(named: path) { activity in
                tabs.buttons["记录"].tap()
                let rows = app.buttons.matching(identifier: "day-record-row")
                try XCTSkipUnless(rows.firstMatch.waitForExistence(timeout: 5), "Requires a simulator with sample punches")
                if path != "no-sheet" {
                    let second = rows.element(boundBy: 1)
                    let row = rows.count > 1 && second.isHittable ? second : rows.firstMatch
                    row.tap()
                    let detail = app.buttons["day-detail-add"]
                    XCTAssertTrue(detail.waitForExistence(timeout: 5))
                    if path == "outside" {
                        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
                    } else {
                        app.buttons["关闭"].firstMatch.tap()
                    }
                    XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
                }
                tabs.buttons["今天"].tap()
                XCTAssertTrue(punch.waitForExistence(timeout: 5))
                XCTAssertTrue(punch.isEnabled && addPunch.isEnabled)
                XCTAssertTrue(punch.isHittable && addPunch.isHittable)
                XCTAssertFalse(punch.frame.intersects(addPunch.frame))
                XCTAssertEqual(punch.frame, initialPunch)
                XCTAssertEqual(addPunch.frame, initialAdd)
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.name = "today-after-\(path)"
                screenshot.lifetime = .keepAlways
                activity.add(screenshot)
            }
        }
        addPunch.tap()
        let cancel = app.buttons["entry-editor-cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testMonthControlsAfterDismissingRecordAndSwitchingTabs() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-TracePunchAppearance")
        app.launch()
        let tabs = app.tabBars.firstMatch
        let previous = app.buttons["上个月"]
        let next = app.buttons["下个月"]
        tabs.buttons["统计"].tap()
        XCTAssertTrue(previous.waitForExistence(timeout: 10))
        let initial = previous.frame
        for outside in [true, false] {
            tabs.buttons["记录"].tap()
            let row = app.buttons.matching(identifier: "day-record-row").firstMatch
            try XCTSkipUnless(row.waitForExistence(timeout: 5), "Requires a simulator with sample punches")
            row.tap()
            let detail = app.buttons["day-detail-add"]
            XCTAssertTrue(detail.waitForExistence(timeout: 5))
            if outside {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
            } else {
                app.buttons["关闭"].firstMatch.tap()
            }
            tabs.buttons["统计"].tap()
            XCTAssertTrue(previous.waitForExistence(timeout: 5))
            XCTAssertTrue(previous.isHittable && next.isHittable)
            XCTAssertEqual(previous.frame, initial)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = outside ? "statistics-after-outside" : "statistics-after-close"
            shot.lifetime = .keepAlways
            add(shot)
            previous.tap()
            XCTAssertTrue(app.buttons["回到本月"].waitForExistence(timeout: 5))
            next.tap()
            XCTAssertTrue(app.buttons["回到本月"].waitForNonExistence(timeout: 5))
        }
        tabs.buttons["记录"].tap()
        let menu = app.buttons["records-month-menu"]
        if menu.waitForExistence(timeout: 2) {
            XCTAssertTrue(menu.isHittable)
            let older = app.buttons["上一个有记录的月份"]
            let newer = app.buttons["下一个有记录的月份"]
            let first = older.isEnabled ? older : newer
            let second = older.isEnabled ? newer : older
            first.tap()
            XCTAssertTrue(second.isEnabled)
            second.tap()
        }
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
        let manage = app.buttons["管理今日记录"].firstMatch
        XCTAssertTrue(manage.waitForExistence(timeout: 10))
        let timeline = XCTAttachment(screenshot: app.screenshot())
        timeline.name = "today-timeline"
        timeline.lifetime = .keepAlways
        add(timeline)
        manage.tap()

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
        XCTAssertTrue(delete.exists)
        XCTAssertGreaterThan(confirm.frame.minY, delete.frame.maxY)

        app.buttons["cancel-inline-delete"].tap()
        let add = app.buttons["day-detail-add"]
        let detailTitle = app.navigationBars.firstMatch.label
        add.tap()
        let cancel = app.buttons["entry-editor-cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(app.datePickers["entry-editor-time"].exists)
        cancel.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(app.navigationBars.firstMatch.label, detailTitle)
        XCTAssertTrue(delete.exists, "Canceling a backfill should return to the selected day's punches")
    }
}

extension ReportSharingTests {
    @MainActor
    func testLatestRecoveryCanBeCancelledAndReopened() {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestTab", "settings"]
        app.launch()
        let holidays = app.buttons["settings-holidays"]
        XCTAssertTrue(holidays.waitForExistence(timeout: 5))
        holidays.tap()
        XCTAssertTrue(app.buttons["update-holidays"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let backup = app.buttons["settings-backup"]
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        for _ in 0..<4 where !backup.isHittable { app.swipeUp() }
        backup.tap()
        let latest = app.buttons["restore-latest"]
        for _ in 0..<4 where !latest.isHittable { app.swipeUp() }
        XCTAssertTrue(latest.isHittable)
        let replace = app.buttons["用最近有效副本替换"]
        for _ in 0..<2 {
            latest.tap()
            XCTAssertTrue(replace.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["用所选文件替换"].exists)
            let cancel = app.buttons["取消"].firstMatch
            if cancel.isHittable {
                cancel.tap()
            } else {
                // A popover can omit its cancel button. Tap outside it.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.1)).tap()
            }
            XCTAssertTrue(replace.waitForNonExistence(timeout: 5))
            XCTAssertTrue(latest.isEnabled)
        }
    }
}
