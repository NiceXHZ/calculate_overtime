package com.liu.overtime.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.kyant.backdrop.backdrops.LayerBackdrop
import com.kyant.backdrop.backdrops.layerBackdrop
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

internal val LocalGlass = staticCompositionLocalOf { false }

@Composable
internal fun AttendanceBackdrop(modifier: Modifier = Modifier) {
    val dark = MaterialTheme.colorScheme.background.luminance() < .2f
    Canvas(modifier) {
        val page = if (dark) Color(0xFF13211B) else Color(0xFFDEE9E1)
        val shadow = if (dark) Color(0xFF18212D) else Color(0xFFCFD9E2)
        val glow = if (dark) Color(0xFF284337) else Color(0xFFBFD8C6)
        val rim = if (dark) Color(0xFF8FB39C) else Color.White
        val w = size.width
        drawRect(Brush.linearGradient(listOf(page, shadow), Offset(w, 0f), Offset(0f, size.height)))
        drawRect(Brush.radialGradient(listOf(glow, glow.copy(alpha = 0f)), Offset(w, 0f), w * 1.25f))
        drawRect(Brush.radialGradient(listOf(shadow, shadow.copy(alpha = 0f)), Offset(0f, size.height * .55f), w * .95f))
        drawCircle(Brush.linearGradient(listOf(rim.copy(alpha = if (dark) .23f else .55f), rim.copy(alpha = .04f))),
            w * .675f - 13.dp.toPx(), Offset(w * .805f, w * .285f), style = Stroke(26.dp.toPx()))
    }
}

@Composable
internal fun Kicker(text: String) {
    val tint = MaterialTheme.colorScheme.primary
    Row(Modifier.clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(5.dp).background(tint, RoundedCornerShape(50)))
        Text(text, color = tint, fontSize = 11.sp, lineHeight = 15.sp, letterSpacing = 1.5.sp,
            fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Monospace)
    }
}

@Composable
internal fun GlassCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    hero: Boolean = false,
    padding: PaddingValues = PaddingValues(16.dp),
    actionBackdrop: LayerBackdrop? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = MaterialTheme.colorScheme
    val dark = colors.surface.luminance() < .2f
    val shape = RoundedCornerShape(25.dp)
    val surface = if (dark) Color(0xFF23352C) else Color(0xFFEBF2ED)
    val rim = if (dark) Color(0xFF8FB39C) else Color.White
    val fill = when {
        hero && dark -> listOf(Color(0xFF315440), Color(0xFF253C30))
        hero -> listOf(Color(0xFFC6E0CE), Color(0xFFE5EFE4))
        else -> listOf(surface.copy(alpha = .94f), surface.copy(alpha = if (LocalGlass.current) .69f else .89f))
    }
    Box(modifier.fillMaxWidth()
        .shadow(9.dp, shape, clip = false, ambientColor = colors.onSurface.copy(alpha = .09f),
            spotColor = Color.Black.copy(alpha = .09f))
        .clip(shape)
        .border(1.dp, Brush.linearGradient(listOf(rim.copy(alpha = if (dark) .46f else .9f),
            colors.outlineVariant.copy(alpha = .65f))), shape)
        .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)) {
        // Sample only the artwork. Capturing the action buttons would feed their output back into the lens.
        Canvas(Modifier.matchParentSize().then(if (actionBackdrop != null) Modifier.layerBackdrop(actionBackdrop) else Modifier)) {
            drawRect(Brush.linearGradient(fill))
            if (hero) {
                val center = Offset(size.width - 44.dp.toPx(), size.height - 32.dp.toPx())
                drawCircle(colors.primary.copy(alpha = .13f), 80.dp.toPx(), center, style = Stroke(20.dp.toPx()))
                drawCircle(rim.copy(alpha = .42f), 57.dp.toPx(), center, style = Stroke(12.dp.toPx()))
                drawCircle(colors.primary.copy(alpha = .06f), 43.dp.toPx(), center)
            }
        }
        Column(Modifier.fillMaxWidth().padding(padding), content = content)
    }
}

@Composable
internal fun IconBadge(icon: ImageVector, modifier: Modifier = Modifier) {
    Box(modifier.size(32.dp).clip(RoundedCornerShape(10.dp))
        .background(MaterialTheme.colorScheme.primaryContainer.copy(alpha = .7f)), contentAlignment = Alignment.Center) {
        Icon(icon, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(18.dp))
    }
}

@Composable
internal fun NumericValue(value: String, unit: String, hero: Boolean = false) {
    Row(Modifier.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        BasicText(value, Modifier.weight(1f, fill = false).alignByBaseline(), maxLines = 1, softWrap = false,
            style = LocalTextStyle.current.copy(fontSize = 28.sp, lineHeight = 34.sp, fontWeight = FontWeight.Bold,
                color = if (hero) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface),
            autoSize = TextAutoSize.StepBased(10.sp, 28.sp, .5.sp))
        Text(unit, Modifier.alignByBaseline(), fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
