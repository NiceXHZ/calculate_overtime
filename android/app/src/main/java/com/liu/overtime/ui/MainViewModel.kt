package com.liu.overtime.ui

import android.app.Application
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.liu.overtime.data.*
import com.liu.overtime.domain.*
import com.liu.overtime.widget.AttendanceWidget
import com.liu.overtime.widget.WidgetPinRequests
import com.liu.overtime.widget.QuickPunchFeedback
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import java.time.*

data class Preferences(
    val cutoff: LocalTime = LocalTime.of(17, 30),
    val glass: Boolean = true,
    val dark: String = "system",
    val pickerSound: Boolean = true,
    val pickerHaptics: Boolean = true,
    val quickPunchHaptics: Boolean = true,
    val haptics: Boolean = true,
)
sealed interface EntrySave {
    data object Idle : EntrySave
    data object Saving : EntrySave
    data object Saved : EntrySave
    data class Failed(val reason: String) : EntrySave
}
data class Notice(val text: String, val undo: Instant? = null, val undoRevision: Long? = null)
data class MonthSummary(val month: YearMonth, val days: List<DaySummary>)

@OptIn(ExperimentalCoroutinesApi::class)
class MainViewModel(application: Application) : AndroidViewModel(application) {
    private val context: Application = application
    val store = RecordStore.get(context)
    val state = store.state
    val widgetPin = WidgetPinRequests.get(context)
    private val shared = context.getSharedPreferences("preferences", 0)
    private val mutablePrefs = MutableStateFlow(Preferences(
        runCatching { LocalTime.parse(shared.getString("cutoff", "17:30")) }.getOrDefault(LocalTime.of(17,30)),
        shared.getBoolean("glass", true), shared.getString("dark", "system") ?: "system",
        shared.getBoolean("pickerSound", true), shared.getBoolean("pickerHaptics", true),
        shared.getBoolean(QuickPunchFeedback.PreferenceKey, true), shared.getBoolean("haptics", true)))
    val preferences = mutablePrefs.asStateFlow()
    val month = MutableStateFlow(YearMonth.now(WorkZone))
    // No timer work while the UI has no lifecycle-active collectors.
    val clock = minuteClock { checkHolidays() }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(0), ZonedDateTime.now(WorkZone))
    val calendar = MutableStateFlow(HolidayCalendar(emptyMap()))
    val refreshing = MutableStateFlow(false)
    val busy = MutableStateFlow(false)
    private val messages = kotlinx.coroutines.channels.Channel<Notice>(kotlinx.coroutines.channels.Channel.BUFFERED)
    val notices = messages.receiveAsFlow()
    private val holidays = HolidayStore(context)
    val summaries = combine(state, month, calendar, preferences) { records, selectedMonth, holidays, prefs ->
        SummaryInput(records.records, selectedMonth, holidays.days, prefs.cutoff)
    }.distinctUntilChanged().mapLatest { input ->
        withContext(Dispatchers.Default) { MonthSummary(input.month, Overtime.month(input.records, input.month, input.holidays, input.cutoff)) }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(0), MonthSummary(month.value, emptyList()))
    private fun checkHolidays(manual: Boolean = false) {
        if (refreshing.value) return
        refreshing.value = true
        viewModelScope.launch {
            try {
                if (calendar.value.days.isEmpty()) {
                    calendar.value = withContext(Dispatchers.IO) { holidays.read() }
                }
                val current = calendar.value
                val result = withContext(Dispatchers.IO) { holidays.refresh(current, manual) }
                calendar.value = result
                if (manual) messages.send(Notice(when {
                    result.refreshFailed -> result.message(month.value.year)
                    result.days == current.days -> "已检查，节假日安排没有变化。"
                    else -> "已更新，统计已按新安排重新计算。"
                }))
            } finally { refreshing.value = false }
        }
    }

    init {
        viewModelScope.launch(Dispatchers.IO) { store.load() }
        checkHolidays()
    }

    private val entry = MutableStateFlow<EntrySave>(EntrySave.Idle)
    val entrySave = entry.asStateFlow()
    fun clearEntryResult() { if (entry.value != EntrySave.Saving) entry.value = EntrySave.Idle }

    private fun action(backfill: Boolean = false, block: suspend () -> Notice) {
        if (busy.value) {
            if (backfill && entry.value != EntrySave.Saving) entry.value = EntrySave.Failed("正在保存，请稍后再试")
            return
        }
        if (backfill) entry.value = EntrySave.Saving
        viewModelScope.launch {
            busy.value = true
            try {
                val notice = withContext(Dispatchers.IO) {
                    val result = block()
                    // A launcher refresh failure must never turn a committed punch into a retry.
                    try { AttendanceWidget.updateAll(context) }
                    catch (e: CancellationException) { throw e }
                    catch (_: Exception) { return@withContext result.copy(text = result.text + "，小组件稍后刷新") }
                    result
                }
                if (backfill) entry.value = EntrySave.Saved
                messages.send(notice)
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                val reason = e.message ?: "操作失败，请重试"
                if (backfill) entry.value = EntrySave.Failed(reason) else messages.send(Notice(reason))
            }
            finally { busy.value = false }
        }
    }
    fun punch() = action {
        val result = store.punch()
        Notice(if (result.added) "已记录 ${result.instant.atZone(WorkZone).toLocalTime().withNano(0)}" else RecordStore.DUPLICATE_NOTICE,
            if (result.added) result.instant else null, if (result.added) result.revision else null)
    }
    fun punchFromShortcut() {
        if (busy.value) messages.trySend(Notice("正在保存，请稍后再试"))
        else punch()
    }
    fun undo(instant: Instant, revision: Long? = null) = action { store.undoPunch(instant, revision); Notice("已撤销本次打卡") }
    fun add(date: LocalDate, time: LocalTime) = action(backfill = true) {
        require(!date.isAfter(LocalDate.now(WorkZone))) { "不能补录未来日期" }
        val instant = date.atTime(time).atZone(WorkZone).toInstant()
        require(!instant.isAfter(Instant.now())) { "不能补录未来时间" }
        val result = store.punch(instant, guard = false)
        Notice("补卡已保存", result.instant, result.revision)
    }
    fun remove(date: LocalDate, index: Int, expected: Instant? = null) = action { store.remove(date, index, expected); Notice("已删除，修改前副本已保留") }
    fun import(uri: Uri, replace: Boolean = false) = action {
        val text = context.contentResolver.openInputStream(uri)?.use {
            val bytes = it.readLimited(RecordCodec.MAX_BYTES)
            bytes.decodeToString(throwOnInvalidSequence = true)
        } ?: error("无法打开文件")
        if (replace) {
            store.replace(text)
            Notice("已用所选文件替换本机记录")
        } else Notice("导入完成，新增 ${store.import(text)} 条打卡；原有记录已保留")
    }
    fun export(uri: Uri, csv: Boolean, exportMonth: YearMonth = month.value) = action {
        store.load()
        check(store.state.value.error == null) { store.state.value.error.orEmpty() }
        val text = if (csv) Overtime.csv(Overtime.month(store.state.value.records, exportMonth, calendar.value.days.ifEmpty { holidays.read().days }, preferences.value.cutoff)) else store.export()
        context.contentResolver.openOutputStream(uri, "wt")?.bufferedWriter(Charsets.UTF_8)?.use { it.write(text) } ?: error("无法写入所选位置")
        shared.edit().putLong("lastExport", System.currentTimeMillis()).apply()
        Notice(if (csv) "本月 CSV 已导出" else "完整 JSON 备份已导出，可直接在网页端导入")
    }
    fun recover() = action { store.recoverLatest(); Notice("已恢复最近可用的本地副本") }
    fun updatePreferences(value: Preferences) {
        val previous = preferences.value
        if (previous == value) return
        mutablePrefs.value = value
        shared.edit().putString("cutoff", value.cutoff.toString()).putBoolean("glass", value.glass).putString("dark", value.dark)
            .putBoolean("haptics", value.haptics).putBoolean("pickerSound", value.pickerSound).putBoolean("pickerHaptics", value.pickerHaptics)
            .putBoolean(QuickPunchFeedback.PreferenceKey, value.quickPunchHaptics).apply()
        if (previous.dark != value.dark) viewModelScope.launch(Dispatchers.IO) { AttendanceWidget.updateAll(context) }
    }
    fun updatePreferences(transform: (Preferences) -> Preferences) = updatePreferences(transform(preferences.value))
    fun refreshHolidays() = checkHolidays(manual = true)
}

private data class SummaryInput(val records: List<DayRecord>, val month: YearMonth, val holidays: Map<LocalDate, Holiday>, val cutoff: LocalTime)
