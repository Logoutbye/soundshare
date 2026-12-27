package dev.sharesound.android.ui

import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import kotlin.math.PI
import kotlin.math.pow
import kotlin.math.sin

/**
 * The same animated mark as the Mac app (macOS/Sources/ShareSound/NativeAnimatedBrandMark.swift):
 * the band draws in, the cups pop, two listeners slide in, bob and "hear" sound waves.
 * Holds still if the phone has animations turned off.
 */
@Composable
fun AnimatedLogo(modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val animate = remember {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) != 0f
    }
    var time by remember { mutableFloatStateOf(if (animate) 0f else 10f) }
    LaunchedEffect(animate) {
        if (!animate) return@LaunchedEffect
        val start = androidx.compose.runtime.withFrameNanos { it }
        while (true) {
            androidx.compose.runtime.withFrameNanos { time = (it - start) / 1_000_000_000f }
        }
    }
    Canvas(modifier.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
        scale(size.width / 1024f, pivot = Offset.Zero) { drawMark(time, animate) }
    }
}

private fun DrawScope.drawMark(time: Float, animate: Boolean) {
    val white = Color.White
    drawRoundRect(Color.Black, Offset.Zero, Size(1024f, 1024f), CornerRadius(224f))

    val left = entry(time, 1.2f)
    val right = entry(time, 1.2f)
    val leftBob = if (animate) bob(time, 2.5f) else 0f
    val rightBob = if (animate) bob(time, 4.9f) else 0f

    // Listeners: overlapping white circles, "difference" makes the shared middle dark.
    drawCircle(white.copy(alpha = left), 150f, Offset(432f - 160f * (1 - left), 610f + leftBob), blendMode = BlendMode.Difference)
    drawCircle(white.copy(alpha = right), 150f, Offset(592f + 160f * (1 - right), 610f + rightBob), blendMode = BlendMode.Difference)

    // Headband
    drawArc(
        white, startAngle = 180f, sweepAngle = 180f * time.coerceIn(0f, 1f), useCenter = false,
        topLeft = Offset(212f, 260f), size = Size(600f, 600f),
        style = Stroke(48f, cap = StrokeCap.Round),
    )
    // Ear cups
    val cupAlpha = ((time - 0.8f) / 0.5f).coerceIn(0f, 1f)
    for (x in listOf(172f, 768f)) {
        drawRoundRect(white.copy(alpha = cupAlpha), Offset(x, 520f), Size(84f, 190f), CornerRadius(42f))
    }
    // Eyes
    eye(335f - 160f * (1 - left), 389f - 160f * (1 - left), 362f - 160f * (1 - left), 590f + leftBob, left)
    eye(635f + 160f * (1 - right), 689f + 160f * (1 - right), 662f + 160f * (1 - right), 590f + rightBob, right)

    if (animate) {
        waves(time, 2.5f, 462f, left = true)
        waves(time, 4.9f, 562f, left = false)
    }
}

private fun entry(time: Float, delay: Float): Float {
    val v = ((time - delay) / 1.1f).coerceIn(0f, 1f)
    return 1f - (1f - v).pow(3)
}

private fun bob(time: Float, delay: Float): Float {
    if (time < delay) return 0f
    val phase = ((time - delay) % 4.8f) / 4.8f
    return if (phase < 0.5f) -10f * sin(phase * PI.toFloat() * 2f) else 0f
}

private fun DrawScope.eye(x0: Float, x1: Float, cx: Float, y: Float, alpha: Float) {
    // Quadratic curve (x0,y) -> (x1,y) with control (cx, y+30), written as a cubic.
    val cy = y + 30f
    val path = Path().apply {
        moveTo(x0, y)
        cubicTo(x0 + 2f / 3f * (cx - x0), y + 2f / 3f * (cy - y), x1 + 2f / 3f * (cx - x1), y + 2f / 3f * (cy - y), x1, y)
    }
    drawPath(path, Color.Black.copy(alpha = alpha), style = Stroke(18f, cap = StrokeCap.Round))
}

private fun DrawScope.waves(time: Float, delay: Float, x: Float, left: Boolean) {
    if (time < delay) return
    val phase = ((time - delay) % 4.8f) / 4.8f
    val dot = pulse(phase, 0.14f, 0.18f)
    val small = pulse(phase, 0.23f, 0.28f)
    val large = pulse(phase, 0.32f, 0.37f)
    drawCircle(Color.White.copy(alpha = dot), 10f, Offset(x, 610f))
    for ((radius, alpha) in listOf(30f to small, 62f to large)) {
        drawArc(
            Color.White.copy(alpha = alpha),
            startAngle = if (left) -50f else 130f, sweepAngle = 100f, useCenter = false,
            topLeft = Offset(x - radius, 610f - radius), size = Size(radius * 2, radius * 2),
            style = Stroke(14f, cap = StrokeCap.Round),
        )
    }
}

private fun pulse(phase: Float, start: Float, peak: Float): Float = when {
    phase < start || phase >= 0.48f -> 0f
    phase < peak -> (phase - start) / (peak - start)
    phase < 0.40f -> 1f
    else -> (0.48f - phase) / 0.08f
}
