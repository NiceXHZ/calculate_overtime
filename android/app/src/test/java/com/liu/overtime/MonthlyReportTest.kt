package com.liu.overtime

import com.liu.overtime.domain.DayRecord
import com.liu.overtime.domain.DaySummary
import com.liu.overtime.ui.ReportMonth
import com.liu.overtime.ui.heatLevel
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.YearMonth

class MonthlyReportTest {
    private val month = YearMonth.of(2026, 3) // Sunday through Tuesday, six Monday-based rows.
    private fun day(day: Int, seconds: Long) =
        DaySummary(DayRecord(month.atDay(day), listOf(Instant.EPOCH)), seconds, "", false)

    @Test fun calendarWeeksAndAverageExcludeEmptyDaysAndPreserveFirstTie() {
        val report = ReportMonth(month, listOf(day(31, 3600), day(2, 0), day(1, 3600), day(8, 1800)),
            month.atDay(1), true)
        assertArrayEquals(longArrayOf(3600, 1800, 0, 0, 0, 3600), report.weeks)
        assertEquals(4, report.days.size)
        assertEquals(3, report.overtimeDays)
        assertEquals(3000.0, report.average, 0.0)
        assertEquals(month.atDay(1), report.busiest?.record?.date)
    }

    @Test fun emptyReportHasNoBusiestDayAndHeatThresholdsMatchLegend() {
        val report = ReportMonth(month, emptyList(), month.atDay(1), false)
        assertNull(report.busiest)
        assertEquals(0.0, report.average, 0.0)
        assertEquals(listOf(0, 1, 1, 2, 2, 3, 3, 4),
            listOf(0L, 1, 3599, 3600, 10799, 10800, 21599, 21600).map(::heatLevel))
    }
}
