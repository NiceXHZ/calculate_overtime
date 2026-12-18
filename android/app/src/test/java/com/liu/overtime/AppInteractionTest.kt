package com.liu.overtime

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.liu.overtime.data.RecordStore
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-420dpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class AppInteractionTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    private fun scrollToAbout() {
        compose.onNodeWithTag("main-page").performScrollToNode(hasText("开源许可与数据来源"))
        compose.onNodeWithTag("main-page").performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.ScrollBy) {
            it(0f, compose.activity.resources.displayMetrics.heightPixels.toFloat())
        }
    }

    @Test fun onlyAppearanceShowsMenuAndAuthorOpensProfile() {
        compose.onNodeWithContentDescription("设置").performClick()
        compose.onNodeWithTag("setting-menu", useUnmergedTree = true)
            .assertIsDisplayed()
        compose.onNodeWithText("外观").performClick()
        compose.onAllNodesWithText("深色").onLast().assertIsDisplayed().performClick()
        scrollToAbout()
        val version = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})"
        assertEquals(compose.onNodeWithText(version, useUnmergedTree = true).getUnclippedBoundsInRoot().right,
            compose.onNodeWithText("NiceXHZ", useUnmergedTree = true).getUnclippedBoundsInRoot().right)
        compose.onNodeWithTag("setting-menu", useUnmergedTree = true).assertDoesNotExist()
        compose.onNodeWithText("NiceXHZ").performScrollTo().performClick()
        val intent = org.robolectric.Shadows.shadowOf(compose.activity).nextStartedActivity
        assertEquals(android.content.Intent.ACTION_VIEW, intent.action)
        assertEquals("https://github.com/NiceXHZ", intent.dataString)
    }

    @Test fun licenseDetailsReturnToAnInteractiveList() {
        compose.onNodeWithContentDescription("设置").performClick()
        scrollToAbout()
        compose.onNodeWithText("开源许可与数据来源").performClick()
        for (name in listOf("chinese-days · MIT", "holiday-cn · MIT")) {
            compose.onNodeWithText(name).performScrollTo().performClick()
            compose.onNodeWithContentDescription("关闭$name").performClick()
            compose.onNodeWithText("节假日与调休").assertIsDisplayed()
        }
        compose.onNodeWithContentDescription("关闭开源许可与数据来源").performClick()
        compose.onNodeWithTag("glass-sheet").assertDoesNotExist()
    }

    @Test fun shortcutNavigationClosesOtherPanelsAndRepeatedAddPreservesItsPicker() {
        compose.waitUntil(15_000) { RecordStore.get(compose.activity).state.value.loaded }
        compose.onNodeWithText("设置").performClick()
        compose.onNodeWithText("工作日下班时间").performScrollTo().performClick()
        deliverShortcut(com.liu.overtime.shortcuts.ShortcutAction.RECORDS)
        compose.onNodeWithText("打卡明细").assertIsDisplayed()
        compose.onNodeWithText("完成").assertDoesNotExist()
        deliverShortcut(com.liu.overtime.shortcuts.ShortcutAction.ADD)
        compose.onNodeWithText("补录打卡").assertIsDisplayed()
        compose.onNodeWithText("打卡日期").performClick()
        deliverShortcut(com.liu.overtime.shortcuts.ShortcutAction.ADD)
        compose.onNodeWithContentDescription("月份滚轮").assertIsDisplayed()
        compose.onNodeWithText("保存").assertIsDisplayed()
    }

    @Test fun shortcutPunchWaitsForUnlockAndIsNotReplayedAfterRecreation() {
        val store = RecordStore.get(compose.activity)
        compose.waitUntil(15_000) { store.state.value.loaded }
        // Other interaction tests may have just punched. Expire the shared guard before this scenario.
        Thread.sleep(3_100)
        val before = store.state.value.records.sumOf { it.punches.size }
        val keyguard = compose.activity.getSystemService(android.app.KeyguardManager::class.java)
        compose.runOnIdle { org.robolectric.Shadows.shadowOf(keyguard).setIsDeviceLocked(true) }
        deliverShortcut(com.liu.overtime.shortcuts.ShortcutAction.PUNCH)
        compose.runOnIdle { assertEquals(before, store.state.value.records.sumOf { it.punches.size }) }
        compose.runOnIdle {
            org.robolectric.Shadows.shadowOf(keyguard).setIsDeviceLocked(false)
            compose.activity.onWindowFocusChanged(true)
            compose.activity.onWindowFocusChanged(true)
        }
        compose.waitUntil(10_000) { store.state.value.records.sumOf { it.punches.size } == before + 1 }
        compose.waitUntil(10_000) { compose.onAllNodesWithText("撤销").fetchSemanticsNodes().isNotEmpty() }
        // Wait beyond the guard: otherwise an accidental replay could be hidden by de-duplication.
        Thread.sleep(3_100)
        compose.activityRule.scenario.recreate()
        compose.waitForIdle()
        compose.runOnIdle { assertEquals(before + 1, store.state.value.records.sumOf { it.punches.size }) }
        compose.onNodeWithText("记录打卡").assertIsDisplayed()
    }

    private fun deliverShortcut(action: com.liu.overtime.shortcuts.ShortcutAction) {
        compose.runOnIdle {
            MainActivity::class.java.getDeclaredMethod("onNewIntent", android.content.Intent::class.java)
                .apply { isAccessible = true }
                .invoke(compose.activity, com.liu.overtime.shortcuts.AppShortcuts.intent(compose.activity, action))
        }
    }

    @Test fun outgoingTodayPageCannotPunchWhileRecordsPageIsFadingIn() {
        val store = RecordStore.get(compose.activity)
        compose.waitUntil(15_000) { store.state.value.loaded }
        val before = store.state.value.records.sumOf { it.punches.size }
        val oldPunchPosition = compose.onNodeWithText("记录打卡").fetchSemanticsNode().boundsInRoot.center
        compose.mainClock.autoAdvance = false
        compose.onNodeWithText("记录").performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnClick) { it() }
        compose.mainClock.advanceTimeBy(32)
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(64)
        compose.waitForIdle()
        compose.onNodeWithContentDescription("记录").assertIsSelected()
        // The new page is mostly empty at this location. Its outgoing predecessor is still visible.
        compose.onRoot().performTouchInput { click(oldPunchPosition) }
        compose.mainClock.advanceTimeBy(600)
        compose.waitForIdle()
        compose.runOnIdle { assertEquals(before, store.state.value.records.sumOf { it.punches.size }) }
        compose.onNodeWithText("打卡明细").assertIsDisplayed()
        compose.onNodeWithContentDescription("今天").performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnClick) { it() }
        compose.mainClock.advanceTimeBy(32)
        compose.waitForIdle()
        compose.mainClock.advanceTimeBy(600)
        compose.waitForIdle()
        compose.onNodeWithText("记录打卡").assertIsDisplayed().assertIsEnabled()
        compose.mainClock.autoAdvance = true
    }

    @Test fun punchUndoAndNavigateAllFourScreens() {
        val store = RecordStore.get(compose.activity)
        compose.waitUntil(15_000) { store.state.value.loaded }
        compose.onNodeWithText("记录打卡").assertIsEnabled()
        val before = store.state.value.records.sumOf { it.punches.size }
        compose.onNodeWithText("记录打卡").performClick()
        compose.waitUntil(10_000) { store.state.value.records.sumOf { it.punches.size } == before + 1 }
        compose.waitUntil(10_000) { compose.onAllNodesWithText("撤销").fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText("撤销").performClick()
        compose.waitUntil(10_000) { store.state.value.records.sumOf { it.punches.size } == before }
        compose.onNodeWithText("记录").performClick()
        compose.onNodeWithText("打卡明细").assertIsDisplayed()
        compose.onNodeWithText("统计").performClick()
        compose.onNodeWithText("加班月报").assertIsDisplayed()
        compose.onNodeWithText("设置").performClick()
        compose.onNodeWithContentDescription("设置").assertIsSelected()
        compose.runOnIdle {
            MainActivity::class.java.getDeclaredMethod("onNewIntent",android.content.Intent::class.java).apply { isAccessible = true }
                .invoke(compose.activity,android.content.Intent(compose.activity.intent).putExtra(MainActivity.EXTRA_SHOW_TODAY,true))
        }
        compose.onNodeWithText("记录打卡").assertIsDisplayed()
    }

    @Test fun renderTodayForVisualReview() {
        compose.waitUntil(15_000) { RecordStore.get(compose.activity).state.value.loaded }
        // The library's AGSL shaders require a GPU. Review the documented fallback on the JVM.
        compose.runOnIdle {
            androidx.lifecycle.ViewModelProvider(compose.activity)[com.liu.overtime.ui.MainViewModel::class.java]
                .updatePreferences(com.liu.overtime.ui.Preferences(glass = false))
        }
        compose.waitForIdle()
        // PixelCopy requires a hardware window. Draw the Android view directly for JVM review.
        capture("today")
        compose.onNodeWithText("记录").performClick()
        capture("records")
        compose.onNodeWithText("统计").performClick()
        capture("statistics")
        compose.onNodeWithText("设置").performClick()
        capture("settings")
        scrollToAbout()
        capture("about-author")
        compose.runOnIdle {
            androidx.lifecycle.ViewModelProvider(compose.activity)[com.liu.overtime.ui.MainViewModel::class.java]
                .updatePreferences(com.liu.overtime.ui.Preferences(glass = false, dark = "dark"))
        }
        compose.onNodeWithContentDescription("今天").performClick()
        capture("today-dark")
    }

    @Test fun completePunchSheetAndWheelCutoffSave() {
        val store = RecordStore.get(compose.activity)
        compose.waitUntil(15_000) { store.state.value.loaded }
        val vm = androidx.lifecycle.ViewModelProvider(compose.activity)[com.liu.overtime.ui.MainViewModel::class.java]
        compose.runOnIdle { vm.updatePreferences(com.liu.overtime.ui.Preferences(glass = false)) }
        compose.onNodeWithText("补录").performClick()
        compose.onNodeWithText("保存").assertIsDisplayed().assertIsEnabled()
        compose.onNodeWithContentDescription("打卡时间").performClick()
        compose.onNodeWithContentDescription("小时滚轮").assertIsDisplayed()
        capture("punch-time")
        compose.runOnIdle { vm.updatePreferences { it.copy(dark = "dark") } }
        capture("punch-time-dark")
        compose.runOnIdle { vm.updatePreferences { it.copy(dark = "light") } }
        compose.onNodeWithText("打卡日期").performClick()
        compose.onNodeWithContentDescription("月份滚轮").assertIsDisplayed()
        compose.onNodeWithText("保存").assertIsDisplayed()
        capture("punch-date")
        compose.onRoot().performTouchInput { click(androidx.compose.ui.geometry.Offset(20f, 20f)) }
        compose.onNodeWithContentDescription("月份滚轮").assertDoesNotExist()
        compose.onNodeWithText("补录打卡").assertIsDisplayed()
        capture("punch-compact")
        val before = store.state.value.records.sumOf { it.punches.size }
        compose.onNodeWithText("保存").performClick()
        compose.waitUntil(10_000) { store.state.value.records.sumOf { it.punches.size } == before + 1 }
        compose.onNodeWithText("记录").performClick()
        val dayLabel = java.time.LocalDate.now(com.liu.overtime.domain.WorkZone)
            .format(java.time.format.DateTimeFormatter.ofPattern("MM月dd日 EEE", java.util.Locale.CHINA))
        compose.onNodeWithText(dayLabel).performClick()
        capture("day-detail")
        compose.onNodeWithContentDescription("删除第 1 次打卡").performClick()
        compose.onNodeWithText("确认删除").assertIsDisplayed()
        capture("delete-confirmation")
        compose.onNodeWithText("取消").performClick()
        compose.onNodeWithContentDescription("删除第 1 次打卡").assertIsDisplayed()
        compose.runOnIdle { assertEquals(before + 1, store.state.value.records.sumOf { it.punches.size }) }
        compose.onNodeWithContentDescription("关闭打卡明细 · ${java.time.LocalDate.now(com.liu.overtime.domain.WorkZone)}").performClick()
        compose.onNodeWithText("设置").performClick()
        compose.onNodeWithText("工作日下班时间").performScrollTo().performClick()
        val actions = compose.onNodeWithContentDescription("小时滚轮").fetchSemanticsNode()
            .config[androidx.compose.ui.semantics.SemanticsActions.CustomActions]
        compose.runOnIdle { assertTrue(actions.first { it.label == "增加小时" }.action()) }
        compose.waitForIdle()
        compose.onNodeWithContentDescription("小时滚轮").assert(
            SemanticsMatcher.expectValue(androidx.compose.ui.semantics.SemanticsProperties.StateDescription, "18时"))
        compose.onNodeWithContentDescription("小时滚轮").performTouchInput {
            swipeUp(startY = centerY + 30f, endY = centerY - 70f, durationMillis = 500)
        }
        compose.waitForIdle()
        val chosenHour = compose.onNodeWithContentDescription("小时滚轮").fetchSemanticsNode()
            .config[androidx.compose.ui.semantics.SemanticsProperties.StateDescription].removeSuffix("时").toInt()
        assertNotEquals(18, chosenHour)
        capture("cutoff")
        compose.onNodeWithText("完成").assertIsDisplayed().assertIsEnabled().performClick()
        compose.runOnIdle { assertEquals(java.time.LocalTime.of(chosenHour, 30), vm.preferences.value.cutoff) }
        compose.onNodeWithTag("main-page").performScrollToNode(hasText("恢复最近一次有效副本"))
        compose.onNodeWithText("恢复最近一次有效副本").performScrollTo().performClick()
        compose.onNodeWithText("用最近有效副本替换").assertIsDisplayed()
        capture("restore-confirmation")
        compose.onNodeWithText("取消").performClick()
        compose.onNodeWithTag("main-page").performScrollToNode(hasText("刻度音效"))
        compose.onNodeWithContentDescription("刻度音效").performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnClick) { it() }
        compose.onNodeWithContentDescription("轻触震动").performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnClick) { it() }
        compose.runOnIdle {
            assertFalse(vm.preferences.value.pickerSound)
            assertFalse(vm.preferences.value.pickerHaptics)
            // AndroidViewModelFactory is cached across Robolectric applications. Read the owning app's store.
            val saved = vm.getApplication<android.app.Application>().getSharedPreferences("preferences", 0)
            assertFalse(saved.all.toString(), saved.getBoolean("pickerSound", true))
            assertFalse(saved.all.toString(), saved.getBoolean("pickerHaptics", true))
        }
        compose.onNodeWithTag("main-page").performScrollToNode(hasContentDescription("快捷打卡震动"))
        compose.onNodeWithContentDescription("快捷打卡震动")
            .performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnClick) { it() }
        compose.runOnIdle {
            assertFalse(vm.preferences.value.quickPunchHaptics)
            assertFalse(vm.getApplication<android.app.Application>().getSharedPreferences("preferences", 0)
                .getBoolean(com.liu.overtime.widget.QuickPunchFeedback.PreferenceKey, true))
        }
    }

    @Test @Config(qualifiers = "w640dp-h360dp-240dpi")
    fun landscapeSheetKeepsPickerAndSaveVisible() {
        compose.waitUntil(15_000) { RecordStore.get(compose.activity).state.value.loaded }
        compose.runOnIdle {
            androidx.lifecycle.ViewModelProvider(compose.activity)[com.liu.overtime.ui.MainViewModel::class.java]
                .updatePreferences(com.liu.overtime.ui.Preferences(glass = false, dark = "dark"))
        }
        compose.onNodeWithTag("main-page").performScrollToNode(hasText("补录"))
        compose.onNodeWithText("补录").performScrollTo()
        compose.onNodeWithText("补录").performClick()
        compose.onNodeWithText("保存").assertIsDisplayed()
        compose.onNodeWithContentDescription("打卡时间").performClick()
        compose.onNodeWithContentDescription("小时滚轮").assertIsDisplayed()
        val save = compose.onNodeWithText("保存").fetchSemanticsNode().boundsInRoot
        val root = compose.onRoot().fetchSemanticsNode().boundsInRoot
        assertTrue(save.bottom <= root.bottom)
        assertTrue(save.top >= root.top)
        capture("punch-landscape-dark")
        compose.onNodeWithContentDescription("关闭补录打卡").performClick()
        compose.waitForIdle()
        compose.onNodeWithText("保存").assertDoesNotExist()
        compose.onNodeWithTag("main-page").performScrollToNode(hasText("记录打卡"))
        compose.onNodeWithText("记录打卡").assertIsDisplayed()
    }

    @Test fun thousandsOfPunchesRemainLazyAndCanScrollToTheLastRecord() {
        val store = RecordStore.get(compose.activity)
        compose.waitUntil(15_000) { store.state.value.loaded }
        val vm = androidx.lifecycle.ViewModelProvider(compose.activity)[com.liu.overtime.ui.MainViewModel::class.java]
        compose.runOnIdle { vm.updatePreferences(com.liu.overtime.ui.Preferences(glass = false)) }
        val date = java.time.LocalDate.now(com.liu.overtime.domain.WorkZone)
        val start = date.atStartOfDay(com.liu.overtime.domain.WorkZone).toInstant()
        store.import(com.liu.overtime.domain.RecordCodec.encode(listOf(com.liu.overtime.domain.DayRecord(date, (0 until 1000).map { start.plusSeconds(it.toLong()) }))))
        compose.onNodeWithTag("main-page").performScrollToNode(hasTestTag("today-punch-list"))
        assertTrue(compose.onAllNodes(hasContentDescription("删除第", substring = true)).fetchSemanticsNodes().size < 30)
        compose.onNodeWithText("仅显示最近 10 个打卡时间", substring = true).assertExists()
        compose.onNodeWithText("管理今日记录").performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("记录").performClick()
        val dayLabel = date.format(java.time.format.DateTimeFormatter.ofPattern("MM月dd日 EEE", java.util.Locale.CHINA))
        compose.waitUntil(10_000) { compose.onAllNodesWithText(dayLabel).fetchSemanticsNodes().isNotEmpty() }
        compose.onNodeWithText(dayLabel).performClick()
        compose.onNodeWithTag("sheet-record-list").performScrollToNode(hasContentDescription("删除第 1000 次打卡"))
        compose.onNodeWithContentDescription("删除第 1000 次打卡").assertIsDisplayed()
        assertTrue(compose.onAllNodes(hasContentDescription("删除第", substring = true)).fetchSemanticsNodes().size < 30)
    }

    @Test fun csvExportKeepsRequestedMonthEvenWhenTheSelectedMonthChanges() {
        val store = RecordStore.get(compose.activity)
        compose.waitUntil(15_000) { store.state.value.loaded }
        store.import("""{"2026-09-10":{"entries":"2026-09-10T19:00:00+08:00"},"2026-10-01":{"entries":"2026-10-01T18:00:00+08:00"}}""")
        val vm = androidx.lifecycle.ViewModelProvider(compose.activity)[com.liu.overtime.ui.MainViewModel::class.java]
        val output = File(compose.activity.cacheDir, "month-snapshot.csv")
        compose.runOnIdle {
            vm.month.value = java.time.YearMonth.of(2026, 10)
            vm.export(android.net.Uri.fromFile(output), csv = true, exportMonth = java.time.YearMonth.of(2026, 9))
        }
        compose.waitUntil(10_000) { output.exists() && output.readText().contains("2026-09-10") }
        assertFalse(output.readText().contains("2026-10-01"))
        assertTrue(output.readText().contains("5400"))
    }

    private fun capture(name: String) {
        compose.waitForIdle()
        val bitmap = compose.runOnIdle {
            val view = compose.activity.window.decorView
            android.graphics.Bitmap.createBitmap(view.width, view.height, android.graphics.Bitmap.Config.ARGB_8888).also {
                view.draw(android.graphics.Canvas(it))
            }
        }
        val file = File("build/screenshots/$name.png").apply { parentFile?.mkdirs() }
        file.outputStream().use { assertTrue(bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)) }
        assertTrue(bitmap.width > 300)
    }
}
