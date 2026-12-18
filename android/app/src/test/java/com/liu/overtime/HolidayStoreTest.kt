package com.liu.overtime

import com.liu.overtime.data.HolidayStore
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File
import java.time.LocalDate

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class HolidayStoreTest {
    private val context get() = RuntimeEnvironment.getApplication()
    @Before fun clearCache() {
        File(context.cacheDir, "chinese-days.json").delete()
        context.getSharedPreferences("holidays", 0).edit().clear().commit()
        context.filesDir.listFiles().orEmpty().filter { it.name.startsWith("holidays-") }.forEach { it.delete() }
    }
    @Test fun rejectsWrongYearsEmptyTargetsAndInvalidTypes() {
        val store = HolidayStore(context)
        for (text in listOf(
            """{"year":2025,"days":[{"date":"2026-01-01","isOffDay":true,"name":"元旦"}]}""",
            """{"year":2026,"days":[{"date":"2025-12-31","isOffDay":true,"name":"元旦"}]}""",
            """{"year":2026,"days":[{"date":"2026-01-01","isOffDay":"true","name":"元旦"}]}""",
            """{"year":2026,"days":[]}"""
        )) assertTrue(text, runCatching { store.parse(text, 2026) }.isFailure)
    }

    private fun bundled() = context.assets.open("chinese-days.json").use { it.readBytes() }

    @Test fun corruptCacheAndLegacyNoticesCannotOverrideBundle() {
        File(context.cacheDir, "chinese-days.json").writeText("broken")
        File(context.filesDir, "holidays-2027.json").writeText(
            """{"year":2027,"days":[{"date":"2027-01-31","isOffDay":true,"name":"错误"}]}""")
        val store = HolidayStore(context)
        val calendar = store.read()
        assertEquals((2004..2027).toSet(), calendar.years)
        assertEquals(803, calendar.days.size)
        assertEquals(false, calendar.days[LocalDate.parse("2027-01-31")]?.off)
        assertEquals("春节", calendar.days[LocalDate.parse("2027-02-05")]?.name)
        assertEquals(false, calendar.days[LocalDate.parse("2026-01-04")]?.off)
        assertTrue(calendar.message(2035).contains("暂按"))
        assertEquals(setOf(2025, 2026), store.fallback().years)
    }

    @Test fun rejectsConflictsInvalidDatesMissingYearsAndIncompleteResponses() {
        val store = HolidayStore(context)
        val full = bundled().decodeToString()
        for (text in listOf(
            "<html>", " ".repeat(262145), full.replace("2027-01-31", "2027-02-05"),
            full.replace("2027-01-31", "2027-02-30"), full.replace("2027-10-01", "2027-11-01"),
            full.replace("2026-", "2028-"), full.replace("2027-", "2026-"),
            full.replace(Regex(""""2027-01-01":"[^"]*""""), """"2027-01-01":true"""),
            full.replaceAfter("\"workdays\":", full.substringAfter("\"workdays\":").replace("2027-", "2026-")),
        )) assertTrue(runCatching { store.parseSnapshot(text.toByteArray()) }.isFailure)
    }

    @Test fun mirrorFallbackAndManualRefreshNeverShortenCoverage() {
        val calls = mutableListOf<String>()
        val full = bundled().decodeToString()
        val extended = full.replace(Regex(""""2027-[^"]+":"[^"]+"""")) {
            it.value + "," + it.value.replace("2027-", "2028-")
        }.toByteArray()
        val store = HolidayStore(context) { source ->
            calls += source
            when (calls.size) {
                1 -> byteArrayOf()
                2 -> extended
                else -> bundled()
            }
        }
        val initial = store.read()
        val fresh = store.refresh(initial, manual = false)
        assertEquals(listOf("registry.npmmirror.com", "cdn.jsdelivr.net"), calls.map { java.net.URL(it).host })
        assertTrue(2028 in fresh.years)
        assertEquals(fresh, store.refresh(initial, manual = false))
        val failed = store.refresh(initial, manual = true)
        assertTrue(failed.refreshFailed)
        assertEquals(fresh.days, failed.days)
        assertEquals(fresh, HolidayStore(context).read())
    }

    @Test fun persistentRetryAndWeeklyExpiryRespectBoundariesAndClockRollback() {
        var time = System.currentTimeMillis()
        var calls = 0
        fun store() = HolidayStore(context, { time }) { calls++; error("offline") }
        val initial = store().read()
        store().refresh(initial, false)
        assertEquals(2, calls)
        time += 3_599_999
        store().refresh(initial, false)
        assertEquals(2, calls)
        time++
        store().refresh(initial, false)
        assertEquals(4, calls)
        val saved = initial.copy(updated = time)
        time += 7 * 86_400_000L - 1
        store().refresh(saved, false)
        assertEquals(4, calls)
        time++
        store().refresh(saved, false)
        assertEquals(6, calls)
        time = saved.updated - 1
        store().refresh(saved, false)
        assertEquals(8, calls)
    }
}
