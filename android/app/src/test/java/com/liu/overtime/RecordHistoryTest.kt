package com.liu.overtime

import com.liu.overtime.domain.DayRecord
import com.liu.overtime.domain.WorkZone
import com.liu.overtime.ui.PeriodPreview
import com.liu.overtime.ui.RecordHistory
import com.liu.overtime.ui.periodPreviews
import com.liu.overtime.ui.punchPeriodLabel
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.YearMonth

class RecordHistoryTest {
    private fun day(key: String): DayRecord {
        val date = LocalDate.parse(key)
        return DayRecord(date, listOf(date.atStartOfDay(WorkZone).toInstant()))
    }

    @Test fun skipsEmptyMonthsAndDefaultsToMostRecentPastMonth() {
        val april = day("2026-04-10")
        val november = day("2026-11-19")
        val july = day("2026-07-07").copy(punches = emptyList())
        val history = RecordHistory(listOf(april, day("2026-11-14"), day("2025-10-01"), july, november))
        assertEquals(listOf("2026-11", "2026-04", "2025-10"), history.months.map { it.toString() })
        assertEquals(november, history.byMonth.getValue(history.months.first()).first())
        assertEquals(YearMonth.from(april.date), history.defaultMonth(YearMonth.from(july.date)))
        assertEquals(YearMonth.from(november.date), history.defaultMonth(YearMonth.of(2024, 1)))
        assertNull(RecordHistory(listOf(july)).defaultMonth(YearMonth.from(july.date)))
    }

    @Test fun searchesAllMonthsByDateAndWeekdayIgnoringSpaces() {
        val april = day("2026-04-10")
        val january = day("2025-01-03")
        val history = RecordHistory(listOf(january, april, day("2026-04-11")))
        for (query in listOf("2026-04-10", "4月10日", "04月10日", "2026年4月10日", "04月10日 周五")) {
            assertEquals(query, listOf(april), history.search(query).values.flatten())
        }
        for (query in listOf("周五", "星期 五")) {
            assertEquals(listOf(april, january), history.search(query).values.flatten())
        }
        assertTrue(history.search("04月12日").isEmpty())
    }

    @Test fun previewsAllFivePeriodsWithDuplicateCountsAndMinutePrecision() {
        val record = day("2026-12-04")
        val start = record.punches.single()
        val punches = listOf(start, start, start.plusSeconds(6 * 3600), start.plusSeconds(12 * 3600)) +
            (0L..249L).map { start.plusSeconds(14 * 3600 + it) } + start.plusSeconds(18 * 3600)
        val previews = record.copy(punches = punches).periodPreviews()
        assertEquals(listOf(
            PeriodPreview("凌晨", "12:00", 2),
            PeriodPreview("上午", "06:00", 1),
            PeriodPreview("中午", "12:00", 1),
            PeriodPreview("下午", "02:00 – 02:04", 250),
            PeriodPreview("晚上", "06:00", 1),
        ), previews)
        assertEquals(previews.map { it.label }, listOf(5, 11, 13, 17, 23).map(::punchPeriodLabel))
    }
}
