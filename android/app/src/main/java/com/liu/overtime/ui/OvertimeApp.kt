@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package com.liu.overtime.ui

import android.app.Activity
import android.app.ActivityManager
import android.net.Uri
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.material.icons.automirrored.outlined.FormatListBulleted
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.selection.selectable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.core.view.WindowCompat
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import com.liu.overtime.domain.*
import com.liu.overtime.widget.*
import com.liu.overtime.shortcuts.ShortcutRequest
import com.liu.overtime.shortcuts.ShortcutAction
import java.time.*
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
internal fun ToolbarAction(icon: ImageVector, description: String, enabled: Boolean, onClick: () -> Unit) {
    IconButton(onClick, Modifier.size(48.dp), enabled = enabled) {
        Box(Modifier.size(36.dp).background(MaterialTheme.colorScheme.surface.copy(alpha = .68f), CircleShape),
            contentAlignment = Alignment.Center) {
            Icon(icon, description, Modifier.size(20.dp))
        }
    }
}

@Composable
internal fun OvertimeApp(vm: MainViewModel = viewModel(), todayRequest: Int = 0, shortcutRequest: ShortcutRequest? = null) {
    val state by vm.state.collectAsStateWithLifecycle()
    val prefs by vm.preferences.collectAsStateWithLifecycle()
    val month by vm.month.collectAsStateWithLifecycle()
    val now by vm.clock.collectAsStateWithLifecycle()
    val calendar by vm.calendar.collectAsStateWithLifecycle()
    val entrySave by vm.entrySave.collectAsStateWithLifecycle()
    val busy by vm.busy.collectAsStateWithLifecycle()
    val refreshing by vm.refreshing.collectAsStateWithLifecycle()
    val pinState by vm.widgetPin.state.collectAsStateWithLifecycle()
    val dark = prefs.dark == "dark" || (prefs.dark == "system" && isSystemInDarkTheme())
    val colors = overtimeColorScheme(dark)
    MaterialTheme(colorScheme = colors, typography = Typography()) {
        var tab by rememberSaveable { mutableIntStateOf(0) }
        val activeTab = rememberUpdatedState(tab)
        var adding by rememberSaveable { mutableStateOf(false) }
        var selected by rememberSaveable { mutableStateOf<LocalDate?>(null) }
        var deleting by remember { mutableStateOf<Triple<LocalDate, Int, Instant>?>(null) }
        var recovering by remember { mutableStateOf(false) }
        var choosingCutoff by rememberSaveable { mutableStateOf(false) }
        var pendingImport by rememberSaveable { mutableStateOf<Uri?>(null) }
        var licenses by rememberSaveable { mutableStateOf(false) }
        val otherModalVisible = pendingImport != null || licenses || adding || selected != null || deleting != null || recovering || choosingCutoff
        val pinHelpVisible = !otherModalVisible && pinState.outcome in setOf(PinOutcome.UNCONFIRMED, PinOutcome.UNAVAILABLE)
        val modalVisible = otherModalVisible || pinHelpVisible
        LaunchedEffect(todayRequest) {
            if (todayRequest > 0) {
                tab = 0; adding = false; selected = null; deleting = null; recovering = false; choosingCutoff = false
                pendingImport = null; licenses = false
            }
        }
        LaunchedEffect(shortcutRequest) {
            shortcutRequest?.let { request ->
                tab = if (request.action == ShortcutAction.RECORDS) 1 else 0
                adding = request.action == ShortcutAction.ADD
                selected = null; deleting = null; recovering = false; choosingCutoff = false
                pendingImport = null; licenses = false
            }
        }
        LaunchedEffect(adding, entrySave) {
            if (!adding) vm.clearEntryResult()
        }
        val snackbar = remember { SnackbarHostState() }
        val scope = rememberCoroutineScope()
        LifecycleResumeEffect(pinState.request?.token, pinState.outcome, otherModalVisible) {
            val job = if (!otherModalVisible) scope.launch {
                if (pinState.outcome == PinOutcome.CONFIRMED) {
                    vm.widgetPin.dismiss()
                    scope.launch { snackbar.showSnackbar("${pinState.size} 小组件已添加到桌面") }
                } else if (pinState.request != null) {
                    vm.widgetPin.reconcile()
                    if (vm.widgetPin.state.value.outcome == PinOutcome.PENDING) {
                        // Give the returning launcher's callback a short grace period before showing help.
                        delay(maxOf(600L, vm.widgetPin.remainingWaitMillis()))
                        vm.widgetPin.reconcile(promptIfUnknown = true)
                    }
                }
            } else null
            onPauseOrDispose { job?.cancel() }
        }
        val context = LocalContext.current
        val lowRam = remember(context) { context.getSystemService(ActivityManager::class.java).isLowRamDevice }
        SideEffect {
            (context as? Activity)?.let { activity ->
                WindowCompat.getInsetsController(activity.window, activity.window.decorView).apply {
                    isAppearanceLightStatusBars = !dark
                    isAppearanceLightNavigationBars = !dark
                }
            }
        }
        val systemHaptic = LocalHapticFeedback.current
        val haptic = if (prefs.haptics) systemHaptic else remember { object : HapticFeedback {
            override fun performHapticFeedback(hapticFeedbackType: HapticFeedbackType) = Unit
        } }
        val activeHaptic by rememberUpdatedState(haptic)
        val glass = prefs.glass && !lowRam && Build.VERSION.SDK_INT >= 31
        val savedPages = rememberSaveableStateHolder()
        val density = LocalDensity.current
        var navHeight by remember { mutableIntStateOf(0) }
        val bottomSpace = if (navHeight > 0) with(density) { navHeight.toDp() } + 16.dp else 140.dp
        val backdrop = rememberLayerBackdrop()
        val scrollPositions = List(4) { rememberLazyListState() }
        val summary by vm.summaries.collectAsStateWithLifecycle()
        val summaries = if (summary.month == month) summary.days else emptyList()
        val today = remember(state.records, now.toLocalDate()) { state.records.find { it.date == now.toLocalDate() } }
        val date = now.toLocalDate()
        val ready = state.loaded && state.error == null
        val canExport = ready && !busy && summary.month == month && calendar.days.isNotEmpty()
        val recordedDays = remember(state.records) { state.records.count { it.punches.isNotEmpty() } }
        val import = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { pendingImport = it }
        val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { it?.let { vm.export(it, false) } }
        var exportMonth by rememberSaveable { mutableStateOf(month.toString()) }
        val csv = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { it?.let { vm.export(it, true, YearMonth.parse(exportMonth)) } }
        LaunchedEffect(vm) {
            vm.notices.collect { notice ->
                activeHaptic.performHapticFeedback(HapticFeedbackType.Confirm)
                val result = snackbar.showSnackbar(notice.text, if (notice.undo != null) "撤销" else null, withDismissAction = true,
                    duration = if (notice.undo != null) SnackbarDuration.Long else SnackbarDuration.Short)
                if (result == SnackbarResult.ActionPerformed) notice.undo?.let { vm.undo(it, notice.undoRevision) }
            }
        }
        BackHandler(tab != 0 && !modalVisible) { tab = 0 }
        CompositionLocalProvider(LocalContentColor provides colors.onSurface, LocalGlass provides glass, LocalHapticFeedback provides haptic) {
        Box(Modifier.fillMaxSize().background(colors.background)) {
            Box(Modifier.fillMaxSize().semantics { if (modalVisible) hideFromAccessibility() }) {
            Box(Modifier.fillMaxSize().layerBackdrop(backdrop)) {
                AttendanceBackdrop(Modifier.fillMaxSize())
                Crossfade(tab, animationSpec = tween(GlassMotion.ContentMillis, easing = GlassMotion.Easing), label = "main-pages") { page ->
                    savedPages.SaveableStateProvider(page) {
                        val modifier = Modifier.fillMaxSize().transitionContent(page == activeTab.value)
                            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Top))
                        Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
                            val wide = page == 0 || page == 2
                            val width = Modifier.widthIn(max = if (wide) 912.dp else 662.dp).fillMaxWidth()
                            if (page != 3) Box(width.heightIn(min = 48.dp).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
                                Text(listOf("今天", "记录", "统计")[page], fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                                Box(Modifier.align(Alignment.CenterEnd)) {
                                    if (page == 1) ToolbarAction(Icons.Outlined.Add, "补录", ready && !busy) { adding = true }
                                    if (page == 2) ReportActions(month, summaries, date, month.year in calendar.years, canExport) {
                                        exportMonth = month.toString()
                                        csv.launch("overtime-$month.csv")
                                    }
                                }
                            }
                            val short = androidx.compose.ui.platform.LocalWindowInfo.current.containerSize.height < with(density) { 500.dp.roundToPx() }
                            val list = width.fillMaxHeight().padding(bottom = if (short) bottomSpace - 16.dp else 0.dp).testTag("main-page")
                            val padding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = if (short) 16.dp else bottomSpace)
                            val header: @Composable () -> Unit = {
                                Column {
                                    when (page) {
                                        0 -> AttendanceHeading("今日", "打卡", now.format(DateTimeFormatter.ofPattern("M月d日EEEE", Locale.CHINA)), "ATTENDANCE")
                                        1 -> AttendanceHeading("打卡", "明细", if (recordedDays == 0) null else "共 ${recordedDays} 天有打卡", "DAILY RECORDS")
                                        2 -> AttendanceHeading("加班", "月报", "按月查看打卡与加班分布", "MONTHLY REPORT")
                                        3 -> AttendanceHeading("设置", "", null, "")
                                    }
                                    if (!state.loaded) LinearProgressIndicator(Modifier.fillMaxWidth())
                                    state.error?.let { error ->
                                        Text(error, color = colors.error)
                                        if (page != 3) TextButton({ tab = 3 }) { Text("前往恢复备份") }
                                    }
                                }
                            }
                            if (page == 1) RecordsPage(state.records, scrollPositions[page], padding, list, header) { selected = it }
                            else LazyColumn(list, state = scrollPositions[page], contentPadding = padding,
                                verticalArrangement = Arrangement.spacedBy(if (page == 2) 15.dp else 16.dp)) {
                                item { header() }
                                when (page) {
                                    0 -> item {
                                        val day = remember(today, date, calendar, prefs.cutoff) {
                                            Overtime.summarize(today ?: DayRecord(date, emptyList()), calendar.days, prefs.cutoff)
                                        }
                                        TodayPage(day, prefs.cutoff, ready && !busy, vm::punch, { adding = true }, { selected = date })
                                        if (date.year !in calendar.years) Text(calendar.message(date.year), color = colors.error)
                                    }
                                    2 -> monthlyReport(month, summaries, date, month.year in calendar.years, canExport,
                                        { vm.month.value = it }, { selected = it })
                                    3 -> settingsPage(vm, prefs, pinState, calendar, refreshing, ready, busy,
                                        { choosingCutoff = true },
                                        { import.launch(arrayOf("application/json", "text/plain", "application/octet-stream")) },
                                        { export.launch("overtime_log-$date.json") },
                                        { recovering = true }, { licenses = true })
                                }
                            }
                        }
                    }
                }
            }
            val navShape = CircleShape
            val material = if (glass) Modifier.drawBackdrop(backdrop, { navShape }, effects = {
                blur(16.dp.toPx())
                lens(15.dp.toPx(), 22.dp.toPx())
            }, onDrawSurface = { drawRect(colors.surface.copy(alpha = if (dark) .66f else .48f)) })
            else Modifier.background(colors.surface.copy(alpha = .97f), navShape)
            Box(Modifier.align(Alignment.BottomCenter).onSizeChanged { navHeight = it.height }
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))
                .padding(horizontal = 18.dp, vertical = 10.dp).widthIn(max = 520.dp).fillMaxWidth()
                .shadow(14.dp, navShape, clip = false, ambientColor = Color.Black.copy(alpha = .13f), spotColor = Color.Black.copy(alpha = .1f))
                .then(material).clip(navShape).border(1.dp, Brush.linearGradient(listOf(
                    Color.White.copy(alpha = if (dark) .36f else .93f), colors.outlineVariant.copy(alpha = .32f),
                    Color.White.copy(alpha = if (dark) .15f else .7f))), navShape).padding(5.dp)) {
                val position by animateFloatAsState(tab.toFloat(), spring(.79f, 420f), label = "tab-slide")
                Box(Modifier.matchParentSize().graphicsLayer { translationX = position * size.width / 4 }) {
                    Box(Modifier.fillMaxWidth(.25f).fillMaxHeight().background(colors.primary.copy(alpha = .12f), CircleShape))
                }
                Row {
                    val tabs = listOf(Icons.Outlined.Schedule to "今天", Icons.AutoMirrored.Outlined.FormatListBulleted to "记录",
                        Icons.Outlined.BarChart to "统计", Icons.Outlined.Settings to "设置")
                    tabs.forEachIndexed { index, (icon, label) ->
                        val tint by animateColorAsState(if (tab == index) colors.primary else colors.onSurface, label = "tab")
                        Column(Modifier.weight(1f).clip(CircleShape).selectable(selected = tab == index, role = Role.Tab) {
                            if (tab != index) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                tab = index
                            } else scope.launch { scrollPositions[index].animateScrollToItem(0) }
                        }.padding(vertical = 7.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(icon, label, tint = tint, modifier = Modifier.size(24.dp))
                            Text(label, fontSize = 11.sp, lineHeight = 15.sp, color = tint, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
            SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = bottomSpace, start = 20.dp, end = 20.dp))
            }
            when {
                pinHelpVisible -> WidgetPinHelpSheet(pinState, backdrop, glass, onDismiss = vm.widgetPin::dismiss)
                licenses -> LicenseSheet(backdrop, glass) { licenses = false }
                pendingImport != null -> {
                    val uri = pendingImport!!
                    val dismiss = { pendingImport = null }
                    GlassSheet("导入 JSON 备份", backdrop, glass, dismiss, footer = { close ->
                        if (ready) Button({ close.commit({ vm.import(uri) }, dismiss) }, Modifier.fillMaxWidth(), enabled = !busy) { Text("合并到本机记录") }
                        TextButton({ close.commit({ vm.import(uri, replace = true) }, dismiss) }, Modifier.fillMaxWidth(), enabled = !busy) {
                            Text("用所选文件替换", color = colors.error)
                        }
                        TextButton({ close(dismiss) }, Modifier.fillMaxWidth()) { Text("取消") }
                    }) {
                        Text(if (ready) "合并会保留本机记录。替换后，文件中没有的打卡将不再显示。" else "本机记录尚未载入，无法合并。替换前会保留损坏的原件。")
                    }
                }
                deleting != null -> {
                    val (day, index, instant) = deleting!!
                    GlassConfirmation("删除这笔打卡？", "$day · " + instant.atZone(WorkZone).format(DateTimeFormatter.ofPattern("HH:mm:ss.SSS")),
                        "确认删除", destructive = true, backdrop = backdrop, glass = glass,
                        onDismiss = { deleting = null }, onConfirm = { vm.remove(day, index, instant) })
                }
                recovering -> GlassConfirmation("恢复最近一次有效副本？", "将用最近有效副本替换本机记录。副本之后的新打卡将不再显示，建议先导出原件。",
                    "用最近有效副本替换", destructive = true, backdrop = backdrop, glass = glass,
                    onDismiss = { recovering = false }, onConfirm = { vm.recover() })
                adding -> AddPunchSheet(backdrop, glass, prefs, now, onDismiss = { adding = false },
                    onSave = { d, t -> vm.add(d, t) }, lockedDay = selected, saveState = entrySave)
                choosingCutoff -> CutoffSheet(prefs.cutoff, backdrop, glass, prefs,
                    onDismiss = { choosingCutoff = false },
                    onSave = { time -> vm.updatePreferences { it.copy(cutoff = time) } })
                selected != null -> {
                    val key = selected!!
                    val record = remember(state.records, key) { state.records.find { it.date == key } ?: DayRecord(key, emptyList()) }
                    val day = remember(record, calendar, prefs.cutoff) { Overtime.summarize(record, calendar.days, prefs.cutoff) }
                    val groups = remember(record) { clockRows(record.punches, false).groupBy { it.period } }
                    GlassSheet("打卡明细 · $key", backdrop, glass, onDismiss = { selected = null },
                        toolbar = { close ->
                            TextButton({ close { adding = true } }, enabled = !busy && key <= date) { Text("补录") }
                        }, listContent = { close ->
                            dayDetails(day, groups, busy) { row -> close { deleting = Triple(key, row.index, row.instant) } }
                        }) {}
                }
            }
        }
        }
    }
}
