package com.liu.overtime.ui

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.liu.overtime.domain.DaySummary
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

internal class ReportMonth(
    val month: YearMonth,
    summaries: List<DaySummary>,
    val today: LocalDate,
    val covered: Boolean,
) {
    val title = "${month.year}年${month.monthValue}月"
    val days = summaries.filter { it.record.punches.isNotEmpty() && YearMonth.from(it.record.date) == month }
        .associateBy { it.record.date }.toSortedMap()
    val overtimeDays = days.values.count { it.seconds > 0 }
    val punches = days.values.sumOf { it.record.punches.size }
    val busiest = days.values.maxByOrNull { it.seconds }?.takeIf { it.seconds > 0 }
    val offset = month.atDay(1).dayOfWeek.value - 1
    val weeks = LongArray((month.lengthOfMonth() + offset + 6) / 7).apply {
        days.forEach { (date, day) -> this[(date.dayOfMonth - 1 + offset) / 7] += day.seconds }
    }
    val total = weeks.sum()
    val average = total.toDouble() / overtimeDays.coerceAtLeast(1)
}

internal fun heatLevel(seconds: Long) = when {
    seconds <= 0 -> 0
    seconds < 3600 -> 1
    seconds < 10800 -> 2
    seconds < 21600 -> 3
    else -> 4
}

private fun hours(seconds: Number) = "%.1f".format(Locale.ROOT, seconds.toDouble() / 3600).removeSuffix(".0")

internal fun LazyListScope.monthlyReport(
    month: YearMonth, summaries: List<DaySummary>, today: LocalDate, covered: Boolean,
    canExport: Boolean, onMonth: (YearMonth) -> Unit, onDay: (LocalDate) -> Unit,
) {
    val report = ReportMonth(month, summaries, today, covered)
    item { ReportControls(report, canExport, onMonth) }
    item { ReportContent(report, onDay) }
}

@Composable
private fun ReportControls(report: ReportMonth, canExport: Boolean, onMonth: (YearMonth) -> Unit) {
    val colors = MaterialTheme.colorScheme
    val month = report.month
    val current = YearMonth.from(report.today)
    Column {
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.clip(RoundedCornerShape(50)).background(colors.surface.copy(alpha = .8f)),
                verticalAlignment = Alignment.CenterVertically) {
                IconButton({ onMonth(month.minusMonths(1)) }) { Icon(Icons.Outlined.ChevronLeft, "上个月", Modifier.size(19.dp)) }
                Icon(Icons.Outlined.CalendarMonth, null, Modifier.size(17.dp))
                BasicText(report.title, Modifier.padding(start = 5.dp).widthIn(max = 170.dp), maxLines = 1,
                    style = LocalTextStyle.current.copy(color = colors.onSurface, fontSize = 15.sp, fontWeight = FontWeight.SemiBold),
                    autoSize = TextAutoSize.StepBased(8.sp, 15.sp, .5.sp))
                IconButton({ onMonth(month.plusMonths(1)) }) { Icon(Icons.Outlined.ChevronRight, "下个月", Modifier.size(19.dp)) }
            }
            if (month != current) TextButton({ onMonth(current) }) { Text("回到本月") }
        }
        if (!canExport) ReportNote("正在核对节假日，完成后可导出")
    }
}

@Composable
internal fun ReportActions(
    month: YearMonth, summaries: List<DaySummary>, today: LocalDate, covered: Boolean,
    canExport: Boolean, onCsv: () -> Unit,
) {
    val report = ReportMonth(month, summaries, today, covered)
    var menu by remember(month) { mutableStateOf(false) }
    var preview by remember { mutableStateOf<ReportMonth?>(null) }
    Box {
        IconButton({ menu = true }, enabled = canExport) { Icon(Icons.Outlined.IosShare, "分享与导出") }
        DropdownMenu(menu && canExport, { menu = false }) {
            DropdownMenuItem({ Text("分享月报图片") }, { menu = false; preview = report },
                leadingIcon = { Icon(Icons.Outlined.Image, null) })
            DropdownMenuItem({ Text("导出当月 CSV") }, { menu = false; onCsv() },
                enabled = report.days.isNotEmpty(), leadingIcon = { Icon(Icons.Outlined.TableChart, null) })
        }
    }
    preview?.let { ReportPreview(it) { preview = null } }
}

@Composable
internal fun ReportContent(report: ReportMonth, onDay: ((LocalDate) -> Unit)?) {
    val spacing = Arrangement.spacedBy(15.dp)
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        if (maxWidth >= 700.dp && LocalDensity.current.fontScale < 1.4f) {
            Row(horizontalArrangement = spacing) {
                Column(Modifier.weight(1f), verticalArrangement = spacing) {
                    Metrics(report)
                    CalendarCard(report, onDay)
                }
                Column(Modifier.weight(1f), verticalArrangement = spacing) {
                    Glance(report, onDay)
                    Trend(report)
                }
            }
        } else {
            Column(verticalArrangement = spacing) {
                Metrics(report)
                CalendarCard(report, onDay)
                Glance(report, onDay)
                Trend(report)
            }
        }
    }
}

@Composable
private fun ReportNote(text: String) {
    Text(text, fontSize = 12.sp, lineHeight = 18.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun Metrics(report: ReportMonth) {
    FlowRow(Modifier.fillMaxWidth(), maxItemsInEachRow = if (LocalDensity.current.fontScale >= 1.4f) 1 else 2,
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        val card = Modifier.weight(1f).semantics(mergeDescendants = true) {}
        MetricCard(card, "本月加班", Icons.Outlined.Schedule, hours(report.total), "小时",
            if (report.total > 0) durationLabel(report.total) else "工作日与休息日合计", true)
        MetricCard(card, "记录天数", Icons.Outlined.CalendarMonth, report.days.size.toString(), "天", "共 ${report.punches} 次打卡")
        MetricCard(card, "加班天数", Icons.Outlined.AutoAwesome, report.overtimeDays.toString(), "天", "只计有加班的日期")
        MetricCard(card, "平均加班", Icons.Outlined.BarChart, hours(report.average), "小时 / 天", "按加班天数平均")
    }
}

@Composable
private fun MetricCard(modifier: Modifier, label: String, icon: ImageVector, value: String, unit: String, note: String, hero: Boolean = false) {
    GlassCard(modifier, hero = hero, padding = PaddingValues(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f), fontSize = 13.sp, fontWeight = FontWeight.Medium)
            Icon(icon, null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        NumericValue(value, unit, hero)
        ReportNote(note)
    }
}
@Composable private fun heatColors(): List<Color> = if (MaterialTheme.colorScheme.surface.luminance() < .2f)
    listOf(Color(0xFF25392D), Color(0xFF36583F), Color(0xFF4B7855), Color(0xFF72A67F), Color(0xFFA7DCB3))
    else listOf(Color(0xFFEDF1ED), Color(0xFFD5E7DA), Color(0xFFAFD1B9), Color(0xFF6AAB87), Color(0xFF267251))

@Composable
private fun ReportHeading(title: String, kicker: String, icon: ImageVector) {
    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Kicker(kicker)
            Text(title, Modifier.semantics { heading() }, fontFamily = FontFamily.Serif,
                fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        }
        IconBadge(icon)
    }
}

@Composable
private fun CalendarCard(report: ReportMonth, onDay: ((LocalDate) -> Unit)?) {
    val heat = heatColors()
    GlassCard(padding = PaddingValues(horizontal = 5.dp, vertical = 16.dp)) {
        Box(Modifier.padding(horizontal = 11.dp)) {
            ReportHeading("这一月的节奏", "MONTHLY RHYTHM", Icons.Outlined.CalendarMonth)
        }
        Row(Modifier.padding(top = 12.dp, bottom = 5.dp)) {
            "一二三四五六日".forEach {
                Text(it.toString(), Modifier.weight(1f), textAlign = TextAlign.Center, fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        for (week in report.weeks.indices) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                for (column in 0..6) {
                    val day = week * 7 + column - report.offset + 1
                    if (day !in 1..report.month.lengthOfMonth()) {
                        Spacer(Modifier.weight(1f))
                        continue
                    }
                    val date = report.month.atDay(day)
                    val summary = report.days[date]
                    val seconds = summary?.seconds ?: 0L
                    val punches = summary?.record?.punches?.size ?: 0
                    val fill = heat[heatLevel(seconds)]
                    val ink = when (heatLevel(seconds)) {
                        4 -> if (fill.luminance() < .2f) Color.White else Color(0xFF133022)
                        3 -> Color(0xFF122E21)
                        else -> MaterialTheme.colorScheme.onSurface
                    }
                    val today = date == report.today
                    Column(Modifier.weight(1f).heightIn(min = 48.dp).clip(RoundedCornerShape(8.dp)).background(fill)
                        .then(if (today) Modifier.drawBehind {
                            val width = 1.5.dp.toPx()
                            val dash = 3.dp.toPx()
                            drawRoundRect(ink, Offset(width / 2, width / 2), Size(size.width - width, size.height - width),
                                CornerRadius(7.dp.toPx()), Stroke(width, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash))))
                        } else Modifier)
                        .then(if (onDay != null) Modifier.clickable(role = Role.Button) { onDay(date) } else Modifier)
                        .clearAndSetSemantics {
                            contentDescription = "${if (today) "今天，" else ""}$date，$punches 次打卡，加班 ${durationLabel(seconds)}"
                        }.padding(horizontal = 3.dp, vertical = 4.dp),
                        verticalArrangement = Arrangement.Center) {
                        BasicText(day.toString(), maxLines = 1, softWrap = false,
                            style = LocalTextStyle.current.copy(color = ink, fontWeight = FontWeight.SemiBold,
                                fontSize = 13.sp, lineHeight = 18.sp),
                            autoSize = TextAutoSize.StepBased(7.sp, 13.sp, .5.sp))
                        BasicText(when {
                            seconds > 0 -> "${hours(seconds)}h"
                            punches > 0 -> "已记"
                            else -> "—"
                        }, maxLines = 1, softWrap = false,
                            style = LocalTextStyle.current.copy(color = ink, fontSize = 11.sp, lineHeight = 16.sp),
                            autoSize = TextAutoSize.StepBased(6.sp, 11.sp, .5.sp))
                    }
                }
            }
            Spacer(Modifier.height(4.dp))
        }
        Column(Modifier.padding(horizontal = 11.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            HorizontalDivider(Modifier.padding(vertical = 6.dp))
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                listOf("无加班", "<1h", "1–<3h", "3–<6h", "6h+").forEachIndexed { index, label ->
                    Column(Modifier.padding(end = 4.dp)) {
                        Box(Modifier.size(22.dp, 8.dp).background(heat[index], RoundedCornerShape(3.dp)))
                        Text(label, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
            val hint = listOfNotNull(
                "虚线边框标记今天".takeIf { YearMonth.from(report.today) == report.month },
                "点日期查看打卡".takeIf { onDay != null }
            ).joinToString("，")
            if (hint.isNotEmpty()) ReportNote(hint)
            if (!report.covered) ReportNote("暂无该年节假日数据，暂按星期计算 · 北京时间")
        }
    }
}

@Composable
private fun Glance(report: ReportMonth, onDay: ((LocalDate) -> Unit)?) {
    val busiest = report.busiest
    val colors = MaterialTheme.colorScheme
    GlassCard {
        ReportHeading("月度一瞥", "MONTHLY GLANCE", Icons.Outlined.AutoAwesome)
        Spacer(Modifier.height(12.dp))
        Text(when {
            busiest != null -> "这月有 ${report.overtimeDays} 天，多努力了一点"
            report.days.isNotEmpty() -> "按自己的节奏，刚刚好"
            else -> "留白，也是一种节奏"
        }, fontFamily = FontFamily.Serif, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(8.dp))
        Text(when {
            busiest != null -> "${report.month.monthValue}月${busiest.record.date.dayOfMonth}日是加班最多的一天，留下了 ${durationLabel(busiest.seconds)}的记录。"
            report.days.isNotEmpty() -> "目前没有产生加班时长。完整的打卡，依然值得被记下。"
            else -> "这个月还没有记录。可以切换月份回看，也可以补上遗漏的打卡。"
        }, color = colors.onSurfaceVariant, fontSize = 15.sp, lineHeight = 21.sp)
        if (busiest != null) {
            val date = busiest.record.date
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(colors.primaryContainer.copy(alpha = .55f))
                .then(if (onDay != null) Modifier.clickable { onDay(date) } else Modifier).padding(12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                IconBadge(Icons.Outlined.LocalFireDepartment)
                Column(Modifier.weight(1f)) {
                    Text("最多的一天", color = colors.primary, fontSize = 12.sp)
                    Text(date.format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINA)), fontSize = 14.sp)
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text(durationLabel(busiest.seconds), fontWeight = FontWeight.Bold, fontSize = 15.sp)
                    ReportNote("加班")
                }
                if (onDay != null) Icon(Icons.Outlined.ArrowOutward, null, Modifier.size(16.dp), tint = colors.primary)
            }
        }
    }
}

@Composable
private fun Trend(report: ReportMonth) {
    val maximum = report.weeks.max().coerceAtLeast(1)
    GlassCard {
        ReportHeading("每周加班", "WEEKLY TREND", Icons.Outlined.BarChart)
        Spacer(Modifier.height(12.dp))
        ReportNote("按月历中的周汇总加班时长。")
        report.weeks.forEachIndexed { index, seconds ->
            Row(Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 4.dp).semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.SpaceBetween) {
                ReportNote("第 ${index + 1} 周")
                ReportNote(durationLabel(seconds))
            }
            Box(Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(50)).background(MaterialTheme.colorScheme.primaryContainer)) {
                Box(Modifier.fillMaxWidth(seconds.toFloat() / maximum).fillMaxHeight()
                    .background(MaterialTheme.colorScheme.primary, RoundedCornerShape(50)))
            }
        }
    }
}
