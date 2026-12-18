package com.liu.overtime.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.liu.overtime.BuildConfig
import com.liu.overtime.data.HolidayCalendar
import com.liu.overtime.domain.WorkZone
import com.liu.overtime.widget.*
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
private fun Group(title: String, note: String? = null, rows: @Composable ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Text(title, Modifier.padding(start = 16.dp).semantics { heading() },
            color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 14.sp, fontWeight = FontWeight.Medium)
        GlassCard(padding = PaddingValues(horizontal = 16.dp, vertical = 3.dp), content = rows)
        if (note != null) Text(note, Modifier.padding(horizontal = 16.dp), fontSize = 13.sp, lineHeight = 18.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

private enum class SettingStyle { Plain, Menu, Time, Navigation }

@Composable
private fun Setting(title: String, icon: ImageVector? = null, value: String? = null, enabled: Boolean = true,
                    checked: Boolean? = null, style: SettingStyle = SettingStyle.Plain, action: (() -> Unit)? = null) {
    val colors = MaterialTheme.colorScheme
    val color = when {
        !enabled -> colors.onSurfaceVariant
        action != null && checked == null && style == SettingStyle.Plain -> colors.primary
        else -> colors.onSurface
    }
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp)
        .then(if (action != null && checked == null) Modifier.clickable(enabled = enabled, role = Role.Button, onClick = action) else Modifier)
        .padding(vertical = if (checked == null) 10.dp else 2.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (icon != null) Icon(icon, null, modifier = Modifier.size(21.dp), tint = colors.primary)
        Layout(modifier = Modifier.weight(1f), content = {
            Text(title, fontSize = 17.sp, lineHeight = 22.sp, color = color)
            if (value != null) {
                val time = style == SettingStyle.Time
                val background = if (time) Modifier.background(colors.onSurface.copy(alpha = .065f), RoundedCornerShape(10.dp))
                    .padding(horizontal = 10.dp, vertical = 6.dp) else Modifier
                Text(value, background, fontSize = 15.sp, lineHeight = 21.sp,
                    color = if (time) colors.onSurface else colors.onSurfaceVariant)
            }
        }) { children, constraints ->
            val loose = constraints.copy(minWidth = 0)
            val detail = children.getOrNull(1)?.measure(loose)
            val width = constraints.maxWidth
            val available = width - (detail?.width ?: 0) - 8.dp.roundToPx()
            val stacked = detail != null && children.first().maxIntrinsicWidth(loose.maxHeight) > available
            val labelWidth = if (stacked || detail == null) width else available
            val label = children.first().measure(loose.copy(minWidth = labelWidth, maxWidth = labelWidth))
            if (stacked) {
                val offset = label.height + 3.dp.roundToPx()
                layout(width, offset + detail.height) {
                    label.placeRelative(0, 0)
                    detail.placeRelative(0, offset)
                }
            } else {
                val height = maxOf(label.height, detail?.height ?: 0)
                layout(width, height) {
                    label.placeRelative(0, (height - label.height) / 2)
                    detail?.placeRelative(width - detail.width, (height - detail.height) / 2)
                }
            }
        }
        if (checked != null) Switch(checked, { action?.invoke() }, Modifier.semantics { contentDescription = title }, enabled = enabled)
        else when (style) {
            SettingStyle.Menu -> Icon(Icons.Outlined.UnfoldMore, null, Modifier.size(17.dp).testTag("setting-menu"), tint = colors.onSurfaceVariant)
            SettingStyle.Navigation -> Icon(Icons.Outlined.ChevronRight, null, Modifier.size(17.dp), tint = colors.onSurfaceVariant)
            else -> Unit
        }
    }
}

@Composable
private fun Separator() = HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = .62f))

@Composable
private fun Appearance(prefs: Preferences, vm: MainViewModel) {
    var open by remember { mutableStateOf(false) }
    val choices = mapOf("system" to "跟随系统", "light" to "浅色", "dark" to "深色")
    Box {
        Setting("外观", Icons.Outlined.Contrast, choices[prefs.dark], style = SettingStyle.Menu) { open = true }
        DropdownMenu(open, { open = false }) {
            choices.forEach { (key, name) ->
                DropdownMenuItem({ Text(name) }, {
                    vm.updatePreferences { it.copy(dark = key) }
                    open = false
                }, trailingIcon = { if (prefs.dark == key) Icon(Icons.Outlined.Check, null) })
            }
        }
    }
}

internal fun LazyListScope.settingsPage(
    vm: MainViewModel, prefs: Preferences, pinState: PinUiState, calendar: HolidayCalendar,
    refreshing: Boolean, ready: Boolean, busy: Boolean, cutoff: () -> Unit,
    openBackup: () -> Unit, export: () -> Unit, recover: () -> Unit, licenses: () -> Unit,
) {
    item { Group("计算") {
        Setting("工作日下班时间", Icons.Outlined.Schedule, prefs.cutoff.attendanceTime(), style = SettingStyle.Time, action = cutoff)
        Separator()
        Setting("打卡时区", Icons.Outlined.Public, "北京时间")
    } }
    item { Group("体验") {
        Appearance(prefs, vm)
        Separator()
        Setting("App 内触感反馈", Icons.Outlined.GraphicEq, checked = prefs.haptics) {
            vm.updatePreferences { it.copy(haptics = !it.haptics) }
        }
        Separator()
        Setting("液态玻璃", Icons.Outlined.BlurOn, checked = prefs.glass) { vm.updatePreferences { it.copy(glass = !it.glass) } }
    } }
    item { Group("中国大陆节假日与调休", "启动时优先使用本地安排，每 7 天自动检查一次。手动更新会立即检查所有年份，失败时保留原数据。") {
        if (calendar.years.isNotEmpty()) {
            Setting("覆盖年份", value = "${calendar.years.min()} – ${calendar.years.max()}")
            Separator()
        }
        if (calendar.updated > 0) Setting("上次更新", value = Instant.ofEpochMilli(calendar.updated).atZone(WorkZone)
            .format(DateTimeFormatter.ofPattern("yyyy/M/d HH:mm", Locale.CHINA)))
        else Setting("当前数据", value = if (calendar.days.isEmpty()) "按星期计算" else "内置安排")
        Separator()
        Setting(if (refreshing) "正在检查节假日" else "更新节假日", Icons.Outlined.Refresh, enabled = !refreshing, action = vm::refreshHolidays)
        if (!refreshing && calendar.refreshFailed) Text("更新失败，继续使用本地节假日安排", fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(bottom = 10.dp))
    } }
    item { Group("本机存储") {
        Setting(if (ready) "本机与小组件共享" else "本机记录未就绪", Icons.Outlined.PhoneAndroid)
    } }
    item { Group("备份与恢复", "导入时可选择合并或替换。修改前最多保留 10 份本机副本，卸载后可能丢失，请定期导出完整 JSON。") {
        Setting("导入 JSON 备份", Icons.Outlined.FileDownload, enabled = !busy, action = openBackup)
        Separator()
        Setting("导出完整 JSON", Icons.Outlined.IosShare, enabled = ready && !busy, action = export)
        Separator()
        Setting("恢复最近一次有效副本", Icons.Outlined.Restore, enabled = !busy, action = recover)
    } }
    item { Group("滚轮反馈") {
        Setting("刻度音效", Icons.AutoMirrored.Outlined.VolumeUp, checked = prefs.pickerSound) { vm.updatePreferences { it.copy(pickerSound = !it.pickerSound) } }
        Separator()
        Setting("轻触震动", Icons.Outlined.Vibration, checked = prefs.pickerHaptics, enabled = prefs.haptics) {
            vm.updatePreferences { it.copy(pickerHaptics = !it.pickerHaptics) }
        }
    } }
    item { Group("桌面与快捷打卡", "点按尺寸添加小组件。也可在快捷设置中添加「打卡」磁贴，或长按应用图标使用快捷操作。") {
        Setting("快捷打卡震动", Icons.Outlined.Widgets, checked = prefs.quickPunchHaptics) {
            vm.updatePreferences { it.copy(quickPunchHaptics = !it.quickPunchHaptics) }
        }
        val widgets = listOf("2×1" to QuickAttendanceWidget::class.java, "2×2" to SmallAttendanceWidget::class.java,
            "3×2" to TodayAttendanceWidget::class.java, "4×1" to StripAttendanceWidget::class.java,
            "4×2" to MediumAttendanceWidget::class.java, "4×3" to LargeAttendanceWidget::class.java)
        FlowRow(Modifier.fillMaxWidth().padding(top = 4.dp), maxItemsInEachRow = 3,
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            widgets.forEach { (label, type) ->
                TextButton({ vm.widgetPin.request(type, label) }, Modifier.weight(1f).heightIn(min = 48.dp),
                    shape = CircleShape, enabled = pinState.outcome != PinOutcome.PENDING, contentPadding = PaddingValues(4.dp),
                    colors = ButtonDefaults.textButtonColors(containerColor = MaterialTheme.colorScheme.primaryContainer)) {
                    Text(label, Modifier.fillMaxWidth(), textAlign = androidx.compose.ui.text.style.TextAlign.Center, fontSize = 14.sp, maxLines = 1)
                }
            }
        }
        if (pinState.outcome == PinOutcome.PENDING) Text("等待桌面确认…", fontSize = 13.sp)
        Spacer(Modifier.height(8.dp))
    } }
    item {
        val context = LocalContext.current
        fun open(path: String) {
            try {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/NiceXHZ$path")))
            } catch (_: android.content.ActivityNotFoundException) {
                android.widget.Toast.makeText(context, "未找到浏览器", android.widget.Toast.LENGTH_SHORT).show()
            }
        }
        Group("关于", "打卡记录保存在本机。更新节假日只下载公开日历，不上传打卡记录。") {
            Setting("加班统计工具", value = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
            Separator()
            Setting("作者", value = "NiceXHZ") { open("") }
            Separator()
            Setting("项目主页与使用说明") { open("/calculate_overtime") }
            Separator()
            Setting("反馈问题") { open("/calculate_overtime/issues") }
            Separator()
            Setting("开源许可与数据来源", style = SettingStyle.Navigation, action = licenses)
        }
    }
}

@Composable
internal fun LicenseSheet(backdrop: com.kyant.backdrop.Backdrop, glass: Boolean, dismiss: () -> Unit) {
    val context = LocalContext.current
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    val texts = mapOf("项目许可证 · GPL-3.0" to "GPL-3.0.txt", "chinese-days · MIT" to "chinese-days-MIT.txt",
        "holiday-cn · MIT" to "holiday-cn-MIT.txt", "Backdrop · Apache-2.0" to "Backdrop-Apache-2.0.txt")
    val name = selected
    if (name == null) {
        GlassSheet("开源许可与数据来源", backdrop, glass, dismiss) {
            Text("节假日与调休", fontWeight = FontWeight.SemiBold)
            Text("优先通过 npmmirror 更新，备用来源为 jsDelivr。holiday-cn 提供 2025、2026 年备用离线安排。", fontSize = 15.sp)
            for (license in texts.keys) Setting(license, style = SettingStyle.Navigation) { selected = license }
        }
    } else {
        GlassSheet(name, backdrop, glass, { selected = null }) {
            val text = remember(name) { context.assets.open("licenses/" + texts.getValue(name)).bufferedReader().use { it.readText() } }
            Text(text, fontSize = 13.sp)
        }
    }
}
