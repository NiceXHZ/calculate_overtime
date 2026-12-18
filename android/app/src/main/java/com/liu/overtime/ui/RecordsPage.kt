package com.liu.overtime.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.liu.overtime.domain.DayRecord
import com.liu.overtime.domain.WorkZone
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

private val ColorScheme.recordSurface get() = if (surface.luminance() < .2f) Color(0xFF23352C) else Color(0xFFEBF2ED)
private val ColorScheme.recordSoft get() = if (surface.luminance() < .2f) Color(0xFF2B493A) else Color(0xFFDAE9DF)
private val dateFormat = DateTimeFormatter.ofPattern("MM月dd日", Locale.CHINA)
private val LocalDate.weekday get() = "一二三四五六日"[dayOfWeek.value - 1]
private val clockFormat = DateTimeFormatter.ofPattern("hh:mm", Locale.ROOT).withZone(WorkZone)
private val periodStarts = listOf(0, 6, 12, 14, 18)
private val periodLabels = listOf("凌晨", "上午", "中午", "下午", "晚上")

internal fun punchPeriodLabel(hour: Int) = periodLabels[periodStarts.indexOfLast { hour >= it }]

internal data class PeriodPreview(val label: String, val range: String, val count: Int)

internal fun DayRecord.periodPreviews(): List<PeriodPreview> = buildList {
    // RecordStore keeps punches sorted. Find each boundary without scanning a long day.
    var start = 0
    for (index in periodStarts.indices) {
        if (start == punches.size) break
        var low = start
        var high = punches.size
        val next = periodStarts.getOrNull(index + 1) ?: 24
        while (low < high) {
            val mid = (low + high) ushr 1
            if (punches[mid].atZone(WorkZone).hour < next) low = mid + 1 else high = mid
        }
        if (low > start) {
            val first = clockFormat.format(punches[start])
            val last = clockFormat.format(punches[low - 1])
            add(PeriodPreview(periodLabels[index], if (first == last) first else "$first – $last", low - start))
            start = low
        }
    }
}

internal class RecordHistory(records: List<DayRecord>) {
    private val days = records.filter { it.punches.isNotEmpty() }.sortedByDescending { it.date }
    val byMonth = days.groupBy { YearMonth.from(it.date) }
    val months = byMonth.keys.toList()

    fun defaultMonth(current: YearMonth) = months.firstOrNull { it <= current } ?: months.firstOrNull()

    // Only build the date index when a search is made. Punch lists never enter the index.
    private val labels by lazy {
        days.map { record ->
            val date = record.date
            val weekday = "星期${date.weekday}"
            val natural = "${date.year}年${date.monthValue}月${date.dayOfMonth}日"
            val padded = "${date.year}年${date.format(dateFormat)}"
            "$date|$natural$weekday|$padded$weekday"
        }
    }

    fun search(query: String): Map<YearMonth, List<DayRecord>> {
        val term = query.filterNot(Char::isWhitespace).replace("周", "星期")
        if (term.isEmpty()) return byMonth
        if ('|' in term) return emptyMap()
        return days.filterIndexed { i, _ -> term in labels[i] }.groupBy { YearMonth.from(it.date) }
    }
}

@Composable
internal fun RecordsPage(
    records: List<DayRecord>,
    listState: LazyListState,
    padding: PaddingValues,
    modifier: Modifier,
    header: @Composable () -> Unit,
    onDay: (LocalDate) -> Unit,
) {
    val history = remember(records) { RecordHistory(records) }
    var selected by rememberSaveable { mutableStateOf<YearMonth?>(null) }
    var query by rememberSaveable { mutableStateOf("") }
    val current = selected?.takeIf { it in history.byMonth } ?: history.defaultMonth(YearMonth.now(WorkZone))
    val focus = LocalFocusManager.current
    val haptics = LocalHapticFeedback.current
    val results = when {
        current == null -> emptyMap()
        query.isBlank() -> mapOf(current to history.byMonth.getValue(current))
        else -> {
            // Keep date formatting and filtering off the UI thread for imported archives.
            val matches by produceState<Map<YearMonth, List<DayRecord>>?>(null, history, query) {
                value = withContext(Dispatchers.Default) { history.search(query) }
            }
            matches
        }
    }

    // A short loading list would clamp the restored scroll position before results arrive.
    val scrolled by remember(listState) { derivedStateOf { listState.firstVisibleItemIndex > 0 } }
    if (results == null && scrolled) {
        Box(modifier.padding(padding)) { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        return
    }
    LazyColumn(modifier, state = listState, contentPadding = padding, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        item { header() }
        if (current == null) {
            item { RecordsEmptyState(false) }
            return@LazyColumn
        }
        item {
            val fill = MaterialTheme.colorScheme.recordSurface.copy(alpha = .8f)
            TextField(
                query, {
                    query = it
                    listState.requestScrollToItem(0)
                },
                Modifier.fillMaxWidth(), singleLine = true, shape = RoundedCornerShape(28.dp),
                leadingIcon = { Icon(Icons.Rounded.Search, null) },
                placeholder = { Text("搜索所有月份的日期或星期", style = MaterialTheme.typography.bodyMedium) },
                trailingIcon = if (query.isEmpty()) null else ({
                    IconButton(onClick = {
                        query = ""
                        focus.clearFocus()
                        listState.requestScrollToItem(0)
                    }) { Icon(Icons.Rounded.Close, "清除搜索") }
                }),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = fill, unfocusedContainerColor = fill,
                    focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent,
                ),
            )
        }
        if (query.isBlank()) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    MonthChooser(history.months, current) {
                        if (it != current) {
                            selected = it
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        }
                    }
                    Text("当月有打卡 ${history.byMonth.getValue(current).size} 天", Modifier.padding(start = 4.dp),
                        fontSize = 15.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        } else if (results == null) {
            item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        } else if (results.isEmpty()) {
            item { RecordsEmptyState(true) }
        } else {
            item {
                Text("找到 ${results.values.sumOf { it.size }} 天记录", Modifier.padding(start = 4.dp),
                    fontSize = 15.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        results?.forEach { (month, days) ->
            if (query.isNotBlank()) item(key = month.toString()) { MonthHeading(month, days.size) }
            items(days, key = { it.date.toEpochDay() }, contentType = { "record" }) { record ->
                RecordPreview(record) {
                    focus.clearFocus()
                    onDay(record.date)
                }
            }
        }
    }
}

@Composable
private fun RecordsEmptyState(search: Boolean) {
    GlassCard {
        Column(Modifier.fillMaxWidth().padding(vertical = 16.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            IconBadge(if (search) Icons.Rounded.SearchOff else Icons.Rounded.Schedule)
            Text(if (search) "未找到匹配的记录" else "暂无打卡记录", fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold)
            Text(if (search) "试试「4月10日」或「周五」" else "在「今天」打卡，或从设置导入 JSON。",
                fontSize = 15.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

private val YearMonth.title get() = "${year}年${monthValue}月"

@Composable
private fun MonthHeading(month: YearMonth, count: Int? = null) {
    Row(Modifier.fillMaxWidth().semantics { heading() }, verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.Rounded.CalendarMonth, null, tint = MaterialTheme.colorScheme.primary)
        Text(month.title, Modifier.weight(1f), fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold)
        if (count != null) Text("$count 天", style = MaterialTheme.typography.labelLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun MonthChooser(months: List<YearMonth>, current: YearMonth, select: (YearMonth) -> Unit) {
    if (months.size == 1) return MonthHeading(current)
    val index = months.indexOf(current)
    var expanded by remember { mutableStateOf(false) }
    val pill = RoundedCornerShape(28.dp)
    Row(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.recordSurface.copy(alpha = .8f), pill),
        verticalAlignment = Alignment.CenterVertically) {
        IconButton({ select(months[index + 1]) }, enabled = index < months.lastIndex,
            colors = IconButtonDefaults.iconButtonColors(contentColor = MaterialTheme.colorScheme.primary)) {
            Icon(Icons.Rounded.ChevronLeft, "上一个有记录的月份")
        }
        Row(Modifier.weight(1f).heightIn(min = 48.dp).clip(pill).clickable(onClickLabel = "切换月份") { expanded = true },
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.CalendarMonth, null, Modifier.size(20.dp), tint = MaterialTheme.colorScheme.primary)
            Text(current.title, Modifier.weight(1f, fill = false), fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold)
            Icon(Icons.Rounded.ExpandMore, null, Modifier.size(18.dp))
        }
        IconButton({ select(months[index - 1]) }, enabled = index > 0,
            colors = IconButtonDefaults.iconButtonColors(contentColor = MaterialTheme.colorScheme.primary)) {
            Icon(Icons.Rounded.ChevronRight, "下一个有记录的月份")
        }
    }
    if (!expanded) return
    val years = remember(months) { months.groupBy { it.year } }
    var year by remember(years) { mutableStateOf(years.keys.singleOrNull()) }
    val options = year?.let { years[it] }
    AlertDialog(
        onDismissRequest = { expanded = false },
        title = { Text(year?.let { "${it}年" } ?: "切换月份") },
        text = {
            if (options == null) {
                val keys = years.keys.toList()
                LazyColumn(Modifier.heightIn(max = 360.dp), state = rememberLazyListState(keys.indexOf(current.year))) {
                    items(keys) { key ->
                        DropdownMenuItem(
                            text = { Text("${key}年") },
                            trailingIcon = { Icon(Icons.Rounded.ChevronRight, null) },
                            onClick = { year = key },
                        )
                    }
                }
            } else LazyColumn(Modifier.heightIn(max = 360.dp)) {
                items(options) { month ->
                    DropdownMenuItem(
                        text = { Text(month.title) },
                        trailingIcon = { if (month == current) Icon(Icons.Rounded.Check, "已选中") },
                        onClick = { expanded = false; select(month) },
                    )
                }
            }
        },
        dismissButton = {
            if (year != null && years.size > 1) TextButton({ year = null }) { Text("返回") }
        },
        confirmButton = { TextButton({ expanded = false }) { Text("取消") } },
    )
}

@Composable
private fun RecordPreview(record: DayRecord, onClick: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    val periods = remember(record) { record.periodPreviews() }
    val largeText = LocalDensity.current.fontScale > 1.3f
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp))
        .background(colors.recordSurface.copy(alpha = .82f))
        .clickable(onClickLabel = "查看单日打卡明细", onClick = onClick)
        .padding(horizontal = 14.dp, vertical = 12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(record.date.dayOfMonth.toString().padStart(2, '0'),
                Modifier.clearAndSetSemantics { }.background(colors.recordSoft, RoundedCornerShape(11.dp)).padding(8.dp),
                color = colors.primary, fontSize = 20.sp, lineHeight = 24.sp, fontWeight = FontWeight.Bold)
            Column(Modifier.weight(1f)) {
                Text("${record.date.format(dateFormat)} 周${record.date.weekday}", fontSize = 15.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold)
                if (largeText) Text("共 ${record.punches.size} 次", fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium, color = colors.onSurfaceVariant)
            }
            if (!largeText) Text("共 ${record.punches.size} 次", fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium, color = colors.onSurfaceVariant)
            Icon(Icons.Rounded.ChevronRight, null, Modifier.size(14.dp), tint = colors.primary)
        }
        Spacer(Modifier.height(9.dp))
        Column(Modifier.fillMaxWidth().background(colors.recordSoft.copy(alpha = .46f), RoundedCornerShape(11.dp))
            .padding(horizontal = 10.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            CompositionLocalProvider(LocalContentColor provides colors.onSurfaceVariant) {
                periods.forEach { period ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(period.label, fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.SemiBold)
                        if (largeText) Spacer(Modifier.weight(1f))
                        else Text(period.range, Modifier.weight(1f), fontSize = 13.sp, lineHeight = 18.sp)
                        Text("${period.count} 次", fontSize = 13.sp, lineHeight = 18.sp)
                    }
                    if (largeText) Text(period.range, fontSize = 13.sp, lineHeight = 18.sp)
                }
            }
        }
    }
}
