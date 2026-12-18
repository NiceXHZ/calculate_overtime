package com.liu.overtime.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.*
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.automirrored.outlined.FormatListBulleted
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.liu.overtime.domain.*
import java.time.*
import java.time.format.DateTimeFormatter
import java.util.Locale

private val detailClock = DateTimeFormatter.ofPattern("hh:mm:ss.SSS", Locale.ROOT).withZone(WorkZone)
private val shortClock = DateTimeFormatter.ofPattern("hh:mm", Locale.ROOT)
internal fun LocalTime.attendanceTime() = punchPeriodLabel(hour) + " " + format(shortClock)
internal fun durationLabel(seconds: Long) = if (seconds < 3600) "${seconds / 60} 分钟"
    else "${seconds / 3600} 小时 ${seconds / 60 % 60} 分"

@Composable
internal fun AttendanceHeading(title: String, accent: String, detail: String?, kicker: String) {
    val colors = MaterialTheme.colorScheme
    Column(Modifier.padding(horizontal = 2.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        if (kicker.isNotEmpty()) Kicker(kicker)
        Text(buildAnnotatedString {
            append(title)
            withStyle(SpanStyle(color = colors.primary)) { append(accent) }
        }, fontFamily = FontFamily.Serif, fontSize = 34.sp, lineHeight = 41.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.semantics { heading() })
        if (detail != null) Text(detail, fontSize = 15.sp, lineHeight = 20.sp, color = colors.onSurfaceVariant)
    }
}

@Composable
private fun GlassAction(text: String, icon: ImageVector, backdrop: Backdrop, prominent: Boolean,
                        enabled: Boolean, modifier: Modifier = Modifier, action: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val dark = colors.surface.luminance() < .2f
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) .95f else 1f, label = "glass-press")
    val tint = if (prominent) {
        if (dark) Color(0xFF9ACCB0) else Color(0xFFA8D5B9)
    } else colors.surface
    val ink = if (!prominent) colors.onSurface else if (dark) Color(0xFF142F23) else Color(0xFF173C2C)
    val glass = LocalGlass.current
    val fill = tint.copy(alpha = if (prominent) .84f else .54f)
    val material = if (glass) Modifier.drawBackdrop(backdrop, { CircleShape }, effects = {
        blur(3.dp.toPx())
        lens(10.dp.toPx(), 15.dp.toPx())
    }, onDrawSurface = { drawRect(fill) }) else Modifier.background(tint.copy(alpha = .9f), CircleShape)
    Row(modifier.graphicsLayer { scaleX = scale; scaleY = scale; alpha = if (enabled) 1f else .55f }
        .heightIn(min = 52.dp).shadow(5.dp, CircleShape, spotColor = Color.Black.copy(alpha = .13f))
        .then(material).clip(CircleShape)
        .border(1.dp, Brush.linearGradient(listOf(Color.White.copy(alpha = .75f), Color.White.copy(alpha = .07f),
            Color.White.copy(alpha = .45f))), CircleShape)
        .clickable(enabled = enabled, role = Role.Button, interactionSource = source, indication = null, onClick = action)
        .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)) {
        Icon(icon, null, Modifier.size(19.dp), tint = ink)
        Text(text, color = ink, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
    }
}

@Composable
private fun SectionLabel(icon: ImageVector, label: String, count: Int = 0) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(icon, null, Modifier.size(20.dp))
        Text(label, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f).semantics { heading() })
        if (count > 0) Text("$count 次", color = MaterialTheme.colorScheme.primary, fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold, modifier = Modifier.background(MaterialTheme.colorScheme.primaryContainer, CircleShape)
                .padding(horizontal = 10.dp, vertical = 5.dp))
    }
}

@Composable
private fun Overview(summary: DaySummary, today: Boolean) {
    val metric: @Composable (String, String, Modifier) -> Unit = { label, value, modifier ->
        Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(label, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(value, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        }
    }
    FlowRow(Modifier.fillMaxWidth(), maxItemsInEachRow = if (LocalDensity.current.fontScale > 1.3f) 1 else 2,
        horizontalArrangement = Arrangement.spacedBy(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        metric(if (today) "已打卡" else "打卡", "${summary.record.punches.size} 次", Modifier.weight(1f))
        metric(if (today) "累计加班" else "加班", durationLabel(summary.seconds), Modifier.weight(1f))
    }
}

@Composable
private fun PunchPanel(summary: DaySummary, cutoff: LocalTime, enabled: Boolean, punch: () -> Unit, add: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val backdrop = rememberLayerBackdrop()
    val latest = summary.record.punches.lastOrNull()
    GlassCard(hero = true, actionBackdrop = if (LocalGlass.current) backdrop else null) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            Icon(Icons.Outlined.Schedule, null, Modifier.size(16.dp), tint = colors.onSurfaceVariant)
            Text("最近打卡", fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = colors.onSurfaceVariant)
        }
        Spacer(Modifier.height(14.dp))
        if (latest == null) Text("今天还没有打卡", fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        else Text(latest.atZone(WorkZone).toLocalTime().attendanceTime(), color = colors.primary, fontSize = 34.sp,
            lineHeight = 41.sp, fontWeight = FontWeight.Bold, style = LocalTextStyle.current.copy(fontFeatureSettings = "tnum"))
        Spacer(Modifier.height(18.dp))
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            if (maxWidth.value < 228 * LocalDensity.current.fontScale) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    GlassAction("记录打卡", Icons.Outlined.Check, backdrop, true, enabled, Modifier.fillMaxWidth(), punch)
                    GlassAction("补录", Icons.Outlined.Add, backdrop, false, enabled, Modifier.fillMaxWidth(), add)
                }
            } else Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                GlassAction("记录打卡", Icons.Outlined.Check, backdrop, true, enabled, Modifier.weight(1f), punch)
                GlassAction("补录", Icons.Outlined.Add, backdrop, false, enabled, action = add)
            }
        }
    }
    GlassCard {
        SectionLabel(Icons.Outlined.BarChart, "今日概览")
        Spacer(Modifier.height(11.dp))
        Overview(summary, true)
        Spacer(Modifier.height(11.dp))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Outlined.CalendarMonth, null, Modifier.size(15.dp), tint = colors.onSurfaceVariant)
            Text(if (summary.off) "休息日 · 按首末两次打卡计算" else "工作日 · ${cutoff.attendanceTime()} 后计入加班",
                fontSize = 13.sp, lineHeight = 18.sp, color = colors.onSurfaceVariant)
        }
        if (summary.off && summary.record.punches.size == 1) Text("还缺一次打卡，本日加班时长暂未计入。",
            color = colors.onSurfaceVariant, fontSize = 13.sp, modifier = Modifier.padding(top = 11.dp))
    }
}

internal data class ClockRow(val instant: Instant, val index: Int, val count: Int) {
    val period = punchPeriodLabel(instant.atZone(WorkZone).hour)
}

// Preserve the original index for deletion even when several punches share a millisecond.
internal fun clockRows(times: List<Instant>, preview: Boolean): List<ClockRow> = buildList {
    var end = times.size
    while (end > 0 && (!preview || size < 10)) {
        val instant = times[end - 1]
        var index = end - 1
        while (index > 0 && times[index - 1] == instant) index--
        add(ClockRow(instant, index, end - index))
        end = index
    }
    if (!preview) reverse()
}

@Composable
private fun PeriodHeading(period: String, count: Int) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(period, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, modifier = Modifier.weight(1f).semantics { heading() })
        Text("$count 次", fontSize = 15.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun ClockLine(row: ClockRow, enabled: Boolean = true, remove: (() -> Unit)? = null) {
    val colors = MaterialTheme.colorScheme
    Row(Modifier.fillMaxWidth().padding(bottom = 8.dp).background(colors.primaryContainer.copy(alpha = .52f), RoundedCornerShape(14.dp))
        .heightIn(min = 58.dp).padding(start = 14.dp, end = if (remove == null) 14.dp else 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        val time = detailClock.format(row.instant)
        Text(buildAnnotatedString {
            append(time.dropLast(4))
            withStyle(SpanStyle(fontSize = 13.sp, color = colors.onSurfaceVariant)) { append(time.takeLast(4)) }
        }, modifier = Modifier.weight(1f), fontSize = 20.sp, fontWeight = FontWeight.SemiBold,
            style = LocalTextStyle.current.copy(fontFeatureSettings = "tnum"))
        if (row.count > 1) Text("×${row.count}", color = colors.onSurfaceVariant, fontSize = 15.sp)
        if (remove != null) IconButton(onClick = remove, enabled = enabled) {
            Icon(Icons.Outlined.DeleteOutline, "删除第 ${row.index + 1} 次打卡", tint = colors.error, modifier = Modifier.size(20.dp))
        }
    }
}

@Composable
private fun TodayTimeline(times: List<Instant>, details: () -> Unit) {
    GlassCard(Modifier.testTag("today-punch-list")) {
        SectionLabel(Icons.AutoMirrored.Outlined.FormatListBulleted, "打卡明细", times.size)
        Spacer(Modifier.height(10.dp))
        if (times.isEmpty()) Text("打卡或补录后，记录会显示在这里。", fontSize = 15.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(vertical = 16.dp))
        else {
            val preview = remember(times) { clockRows(times, true) }
            val count = preview.sumOf { it.count }
            if (count < times.size) Text("仅显示最近 10 个打卡时间，含 $count 次打卡",
                fontSize = 15.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            for ((period, rows) in preview.groupBy { it.period }) {
                PeriodHeading(period, rows.sumOf { it.count })
                for (row in rows) ClockLine(row)
            }
            TextButton(onClick = details) {
                Icon(Icons.Outlined.ChevronRight, null)
                Text("管理今日记录", fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
internal fun TodayPage(day: DaySummary, cutoff: LocalTime, enabled: Boolean, punch: () -> Unit, add: () -> Unit, details: () -> Unit) {
    BoxWithConstraints {
        if (maxWidth >= 640.dp && LocalDensity.current.fontScale <= 1.3f) {
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    PunchPanel(day, cutoff, enabled, punch, add)
                }
                Box(Modifier.weight(1f)) { TodayTimeline(day.record.punches, details) }
            }
        } else Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            PunchPanel(day, cutoff, enabled, punch, add)
            TodayTimeline(day.record.punches, details)
        }
    }
}

internal fun LazyListScope.dayDetails(day: DaySummary, groups: Map<String, List<ClockRow>>, busy: Boolean, delete: (ClockRow) -> Unit) {
    item { GlassCard { Overview(day, false) } }
    if (day.record.punches.isEmpty()) item { Text("这天没有打卡") }
    for ((period, rows) in groups) {
        item { PeriodHeading(period, rows.sumOf { it.count }) }
        items(rows, key = { it.index }) { row -> ClockLine(row, !busy) { delete(row) } }
    }
}
