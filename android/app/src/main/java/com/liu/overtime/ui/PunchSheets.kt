package com.liu.overtime.ui

import androidx.compose.foundation.background
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.liu.overtime.domain.WorkZone
import java.time.*
import java.time.format.DateTimeFormatter

@Composable
internal fun AddPunchSheet(
    backdrop: Backdrop,
    glass: Boolean,
    preferences: Preferences,
    now: ZonedDateTime,
    onDismiss: () -> Unit,
    onSave: (LocalDate, LocalTime) -> Unit,
    lockedDay: LocalDate? = null,
    saveState: EntrySave = EntrySave.Idle,
) {
    var dateText by rememberSaveable { mutableStateOf((lockedDay ?: now.toLocalDate()).toString()) }
    var timeText by rememberSaveable { mutableStateOf(now.toLocalTime().withSecond(0).withNano(0).toString()) }
    var mode by rememberSaveable { mutableIntStateOf(-1) }
    val activeMode = rememberUpdatedState(mode)
    val moving = remember { mutableStateMapOf(0 to false, 1 to false) }
    val date = LocalDate.parse(dateText)
    val time = LocalTime.parse(timeText)
    val future = date.atTime(time).atZone(WorkZone).toInstant().isAfter(now.toInstant())
    val feedback = rememberPickerFeedback(preferences.pickerSound, preferences.haptics && preferences.pickerHaptics)
    val size = LocalWindowInfo.current.containerSize
    val compact = with(LocalDensity.current) { size.height.toDp() < 500.dp && size.width.toDp() > 500.dp }
    val saving = saveState == EntrySave.Saving
    val saved = saveState == EntrySave.Saved
    GlassSheet("补录打卡", backdrop, glass, onDismiss, editor = true, saving = saving, saved = saved, onOutside = { if (moving.values.none { it }) mode = -1 }, toolbar = { _ ->
        Button(onClick = { onSave(date, time) }, enabled = !saving && !saved && !future && moving.values.none { it },
            contentPadding = PaddingValues(horizontal = 14.dp, vertical = 7.dp)) {
            Text("保存", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        }
    }) {
        if (saveState is EntrySave.Failed) Text(saveState.reason, color = MaterialTheme.colorScheme.error, fontSize = 14.sp)
        if (future) Text("请选择已经发生的时间", color = MaterialTheme.colorScheme.error, fontSize = 13.sp)
        val fields: @Composable () -> Unit = {
            PunchFields(date, time, mode, compact && mode != -1, lockedDay != null) { if (moving.values.none { it }) mode = if (mode == it) -1 else it }
        }
        val wheels: @Composable () -> Unit = {
            Crossfade(mode, animationSpec = tween(GlassMotion.ContentMillis, easing = GlassMotion.Easing), label = "punch-picker") { picker ->
                Box(Modifier.transitionContent(picker == activeMode.value)) {
                // Each outgoing wheel owns its busy state until disposal; it cannot unlock the incoming wheel.
                if (picker == 0) DateWheels(date, now.toLocalDate(), feedback, { moving[0] = it }, compact) { dateText = it.toString() }
                else TimeWheels(time, feedback, { moving[1] = it }, compact) { timeText = it.toString() }
                }
            }
        }
        if (mode == -1) fields() else if (compact) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(Modifier.weight(1f)) { fields() }
                Box(Modifier.weight(1.7f)) { wheels() }
            }
        } else {
            fields()
            Spacer(Modifier.height(8.dp))
            wheels()
        }
    }
}

@Composable
private fun PunchFields(date: LocalDate, time: LocalTime, mode: Int, compact: Boolean, locked: Boolean, onSelect: (Int) -> Unit) {
    val fields = listOf("打卡日期" to date.format(DateTimeFormatter.ofPattern("yyyy年M月d日")), "打卡时间" to time.attendanceTime())
    val dark = MaterialTheme.colorScheme.surface.luminance() < .2f
    Column(Modifier.fillMaxWidth().background(if (dark) Color(0xFF23352C) else Color(0xFFEBF2ED), RoundedCornerShape(20.dp))
        .padding(horizontal = if (compact) 4.dp else 12.dp, vertical = 8.dp)) {
        fields.forEachIndexed { index, (label, value) ->
            val enabled = index != 0 || !locked
            Row(Modifier.fillMaxWidth().heightIn(min = if (compact) 48.dp else 62.dp)
                .semantics { contentDescription = label }
                .selectable(selected = mode == index, enabled = enabled, role = Role.Tab) { onSelect(index) },
                verticalAlignment = Alignment.CenterVertically) {
                if (!compact) BasicText(label, modifier = Modifier.weight(1f).padding(end = 4.dp),
                    style = LocalTextStyle.current.copy(fontSize = 17.sp, color = MaterialTheme.colorScheme.onSurface),
                    autoSize = TextAutoSize.StepBased(minFontSize = 12.sp, maxFontSize = 17.sp, stepSize = .5.sp), maxLines = 1)
                BasicText(value, modifier = Modifier.weight(1.65f, fill = true).wrapContentWidth(Alignment.End)
                    .testTag(if (index == 0) "punch-date-value" else "punch-time-value")
                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = .065f), RoundedCornerShape(10.dp))
                    .padding(horizontal = 10.dp, vertical = 7.dp),
                    style = LocalTextStyle.current.copy(fontSize = 17.sp,
                        color = if (mode == index) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface),
                    maxLines = 1, softWrap = false,
                    autoSize = TextAutoSize.StepBased(minFontSize = 10.sp, maxFontSize = 17.sp, stepSize = .5.sp))
            }
            if (index == 0) HorizontalDivider()
        }
    }
}

@Composable
internal fun CutoffSheet(
    initial: LocalTime,
    backdrop: Backdrop,
    glass: Boolean,
    preferences: Preferences,
    onDismiss: () -> Unit,
    onSave: (LocalTime) -> Unit,
) {
    var timeText by rememberSaveable { mutableStateOf(initial.toString()) }
    var moving by remember { mutableStateOf(false) }
    val time = LocalTime.parse(timeText)
    val feedback = rememberPickerFeedback(preferences.pickerSound, preferences.haptics && preferences.pickerHaptics)
    val compact = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.height.toDp() < 500.dp }
    GlassSheet("工作日下班时间", backdrop, glass, onDismiss, footer = { close ->
        Button(onClick = { close.commit({ onSave(time) }, onDismiss) }, enabled = !moving, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
            shape = RoundedCornerShape(18.dp)) { Text("完成", fontSize = 17.sp, fontWeight = FontWeight.SemiBold) }
    }) {
        Text("工作日从这个时间开始计算加班", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        TimeWheels(time, feedback, { moving = it }, compact) { timeText = it.toString() }
    }
}
