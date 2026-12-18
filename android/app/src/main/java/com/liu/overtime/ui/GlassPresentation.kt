package com.liu.overtime.ui

import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.blur
import com.kyant.backdrop.effects.lens
import kotlinx.coroutines.launch
import kotlinx.coroutines.Job

internal object GlassMotion {
    const val PanelMillis = 480
    const val ContentMillis = 320
    const val ReboundMillis = 360
    val Easing = CubicBezierEasing(.32f, 0f, .24f, 1f)
}

/** Keep data commits immediate, while dismissals and replacements wait for the outgoing sheet. */
internal class SheetClose(private val request: (() -> Unit, () -> Unit) -> Unit) {
    operator fun invoke(afterClose: () -> Unit) = request({}, afterClose)
    fun commit(action: () -> Unit, onClosed: () -> Unit) = request(action, onClosed)
}

/** A fading-out page must not expose stale controls through empty areas of its replacement. */
internal fun Modifier.transitionContent(active: Boolean): Modifier =
    if (active) this else this.semantics { hideFromAccessibility() }.pointerInput(Unit) {
        awaitPointerEventScope {
            while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
        }
    }

/** A single-window presentation keeps the sampled backdrop aligned with the sheet.
 *  There is deliberately no partial-expansion anchor: actions are visible on opening.
 */
@Composable
internal fun GlassSheet(
    title: String,
    backdrop: Backdrop,
    glass: Boolean,
    onDismiss: () -> Unit,
    toolbar: (@Composable (SheetClose) -> Unit)? = null,
    editor: Boolean = false,
    saving: Boolean = false,
    saved: Boolean = false,
    onOutside: () -> Unit = {},
    footer: @Composable ColumnScope.(SheetClose) -> Unit = {},
    listContent: (LazyListScope.(SheetClose) -> Unit)? = null,
    content: @Composable ColumnScope.(SheetClose) -> Unit,
) {
    val colors = MaterialTheme.colorScheme
    val dark = colors.surface.luminance() < .2f
    val shape = RoundedCornerShape(34.dp)
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val entry = remember { Animatable(1f) }
    var drag by remember { mutableFloatStateOf(0f) }
    var panelHeight by remember { mutableIntStateOf(0) }
    var reboundJob by remember { mutableStateOf<Job?>(null) }
    var closing by remember { mutableStateOf(false) }
    val currentDismiss by rememberUpdatedState(onDismiss)
    val close = SheetClose { beforeClose, afterClose ->
        if (!closing) {
            closing = true
            reboundJob?.cancel()
            beforeClose()
            scope.launch {
                entry.animateTo(1f, tween(GlassMotion.PanelMillis, easing = GlassMotion.Easing))
                afterClose()
            }
        }
    }
    val dismiss: () -> Unit = { if (!saving) close { currentDismiss() } }
    LaunchedEffect(saved) { if (saved) dismiss() }
    LaunchedEffect(Unit) { if (!saved) entry.animateTo(0f, tween(GlassMotion.PanelMillis, easing = GlassMotion.Easing)) }
    BackHandler(onBack = dismiss)
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val bottomInset = WindowInsets.safeDrawing.union(WindowInsets.ime).getBottom(density)
        val travel = if (panelHeight > 0) panelHeight + bottomInset + with(density) { 20.dp.toPx() }
            else with(density) { maxHeight.toPx() }
        Box(Modifier.fillMaxSize().graphicsLayer {
                alpha = ((1f - entry.value) * (1f - drag / travel)).coerceIn(0f, 1f)
            }
            .background(Color.Black.copy(alpha = if (dark) .45f else .22f))
            .then(if (editor) Modifier.pointerInput(onOutside) { detectTapGestures { onOutside() } }
                else Modifier.clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = dismiss)
                    .semantics { contentDescription = "关闭弹层遮罩" }))
        BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding().imePadding().padding(10.dp)) {
            val compact = maxHeight < 400.dp
            val material = if (glass && Build.VERSION.SDK_INT >= 31) {
                Modifier.drawBackdrop(backdrop, { shape }, effects = {
                    blur(24.dp.toPx())
                    lens(20.dp.toPx(), 28.dp.toPx())
                }, onDrawSurface = {
                    drawRect(colors.surface.copy(alpha = if (dark) .78f else .7f))
                })
            } else Modifier.background(Brush.linearGradient(listOf(colors.surface, colors.surfaceContainerLow)), shape)
            Column(Modifier.align(Alignment.BottomCenter).widthIn(max = 560.dp).fillMaxWidth()
                .heightIn(max = maxHeight)
                .onSizeChanged { panelHeight = it.height }
                .graphicsLayer { translationY = entry.value * travel + drag * (1f - entry.value) }
                .shadow(20.dp, shape, clip = false,
                    ambientColor = Color.Black.copy(alpha = .12f), spotColor = Color.Black.copy(alpha = .12f))
                .then(material).clip(shape)
                .border(1.dp, Brush.linearGradient(if (dark) listOf(colors.outlineVariant, colors.outlineVariant.copy(alpha = .4f))
                    else listOf(Color.White, colors.outlineVariant.copy(alpha = .55f))), shape)
                // Consume taps within the panel instead of passing through to the dimmed page.
                .pointerInput(Unit) { detectTapGestures {} }
                .transitionContent(!closing)
                .testTag("glass-sheet")
                .semantics { paneTitle = title; isTraversalGroup = true; dialog(); dismiss { dismiss(); true } }) {
                Column(Modifier.fillMaxWidth().testTag("sheet-drag-handle").draggable(
                    enabled = !closing && !editor,
                    orientation = Orientation.Vertical,
                    state = rememberDraggableState { drag = (drag + it).coerceAtLeast(0f) },
                    onDragStarted = { reboundJob?.cancel() },
                    onDragStopped = { velocity ->
                        if (drag > with(density) { 72.dp.toPx() } ||
                            (drag >= with(density) { 28.dp.toPx() } && velocity > 1200f)) dismiss()
                        else {
                            reboundJob = scope.launch {
                                Animatable(drag).animateTo(0f,
                                    tween(GlassMotion.ReboundMillis, easing = GlassMotion.Easing)) { drag = value }
                            }
                        }
                    },
                )) {
                    if (!editor) Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 10.dp, bottom = 4.dp)
                        .size(34.dp, 5.dp).background(colors.onSurfaceVariant.copy(alpha = .28f), CircleShape))
                    Row(Modifier.fillMaxWidth().padding(start = if (toolbar != null) 10.dp else 24.dp, end = 10.dp, top = 6.dp, bottom = 10.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        if (toolbar != null) TextButton(onClick = dismiss, enabled = !closing && !saving, modifier = Modifier.semantics { contentDescription = "关闭$title" }) {
                            Text(if (editor) "取消" else "关闭", fontSize = 16.sp)
                        }
                        Text(title, textAlign = if (toolbar != null) androidx.compose.ui.text.style.TextAlign.Center else androidx.compose.ui.text.style.TextAlign.Start,
                            color = colors.onSurface, fontSize = if (toolbar != null) 17.sp else 21.sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-.5).sp, modifier = Modifier.weight(1f))
                        if (toolbar != null) toolbar(close) else IconButton(onClick = dismiss, enabled = !closing, modifier = Modifier.size(44.dp)
                            .background(colors.onSurface.copy(alpha = .06f), CircleShape)) {
                            Icon(Icons.Outlined.Close, "关闭$title", tint = colors.onSurface, modifier = Modifier.size(20.dp))
                        }
                    }
                }
                if (listContent != null) LazyColumn(Modifier.weight(1f, fill = false).fillMaxWidth().testTag("sheet-record-list"),
                    contentPadding = PaddingValues(horizontal = 24.dp), content = { listContent(close) })
                else Column(Modifier.weight(1f, fill = false).fillMaxWidth()
                    .verticalScroll(rememberScrollState()).padding(horizontal = if (toolbar != null) 18.dp else 24.dp)) { content(close) }
                Column(Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp,
                    top = if (compact) 8.dp else 12.dp, bottom = if (compact) 12.dp else 20.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) { footer(close) }
            }
        }
    }
}

@Composable
internal fun GlassConfirmation(
    title: String,
    message: String,
    confirm: String,
    destructive: Boolean = false,
    backdrop: Backdrop,
    glass: Boolean,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    GlassSheet(title, backdrop, glass, onDismiss, footer = { close ->
        Button(onClick = { close.commit(onConfirm, onDismiss) }, modifier = Modifier.fillMaxWidth().heightIn(min = 54.dp),
            shape = RoundedCornerShape(18.dp),
            colors = if (destructive) ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error)
                else ButtonDefaults.buttonColors()) { Text(confirm, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) }
        TextButton(onClick = { close(onDismiss) }, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text("取消", fontSize = 16.sp) }
    }) {
        Text(message, fontSize = 16.sp, lineHeight = 25.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
