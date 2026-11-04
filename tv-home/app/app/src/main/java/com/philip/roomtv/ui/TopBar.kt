package com.philip.roomtv.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale as drawScale
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import com.philip.roomtv.RoomTv
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private const val BTN = 70
private const val GAP = 8
private const val PAD = 12
private const val TOP_Y = 58

/**
 * The shortcuts, as one floating glass capsule centred at the top, like Apple's tab bar. Icons only; the focused
 * one turns solid and its name appears under the capsule.
 */
@Composable
fun BoxScope.TopBar(s: RoomTv) {
    val acts = s.homeActs()
    val width = acts.size * BTN + (acts.size - 1) * GAP + 2 * PAD
    val left = (1920 - width) / 2
    Row(
        Modifier.offset(x = left.dp, y = TOP_Y.dp).surface(((BTN + 2 * PAD) / 2).dp, Nt.Glass).padding(PAD.dp),
        horizontalArrangement = Arrangement.spacedBy(GAP.dp)
    ) {
        acts.forEachIndexed { i, a -> GlassButton(a.id, on = s.zone == "acts" && s.pi == i, live = a.live) }
    }
    val focused = acts.getOrNull(s.pi)
    if (s.zone == "acts" && focused != null) {
        Box(
            Modifier.offset(x = (left + PAD + s.pi * (BTN + GAP) + BTN / 2 - 90).dp, y = (TOP_Y + BTN + 2 * PAD + 14).dp).size(180.dp, 44.dp).surface(22.dp, Nt.Glass),
            contentAlignment = Alignment.Center
        ) { Txt(focused.name, 24, oneLine = true) }
    }
}

@Composable
private fun GlassButton(icon: String, on: Boolean, live: Boolean) {
    Box(
        Modifier.size(BTN.dp).scale(focusScale(on, 1.16f)).graphicsLayer { translationY = if (on) -4.dp.toPx() else 0f }
            .surface((BTN / 2).dp, focusColor(on, Color.Transparent, 140), edge = false),
        contentAlignment = Alignment.Center
    ) {
        Canvas(Modifier.size(40.dp)) { drawAction(icon, if (on) Nt.OnFocus else Nt.Ink) }
        if (live) Box(Modifier.align(Alignment.TopEnd).padding(top = 12.dp, end = 12.dp).size(12.dp).clip(CircleShape).surface(6.dp, Nt.Live, edge = false))
    }
}

private val ICON_PATHS = mapOf(
    "send" to "M3 18a3 3 0 0 1 3 3M3 13a8 8 0 0 1 8 8M3 8V5h18v14h-6",
    "inputs" to "M3 5h18v12H3zM9 21h6M12 8v6M9 11l3 3 3-3",
    "sound" to "M4 9v6h4l5 4V5L8 9zM16.5 9a4 4 0 0 1 0 6M19 6.5a8 8 0 0 1 0 11",
    "quick" to "M3 8h8M17 8h4M3 16h4M13 16h8M14.5 5.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5zM9.5 13.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z",
    "settings" to "M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1",
    "sentence" to "M5 6h14M5 12h9M5 18h12"
)

private val iconCache = HashMap<String, Path>()

private fun DrawScope.drawAction(id: String, ink: Color) {
    val k = size.width / 24f
    when (id) {
        "ps" -> playStationSymbols(k)
        "claude" -> claudeSpark(k)
        else -> {
            val path = iconCache.getOrPut(id) { svgPath(ICON_PATHS.getValue(id)) }
            drawScale(k, k, pivot = Offset.Zero) { drawPath(path, ink, style = Stroke(1.7f, cap = StrokeCap.Round, join = StrokeJoin.Round)) }
        }
    }
}

/** The four face symbols of a PlayStation controller, in their usual colours. Not the trademarked logo. */
private fun DrawScope.playStationSymbols(k: Float) {
    val w = 1.9f * k
    val tri = Path().apply { moveTo(6f * k, 2.4f * k); lineTo(9.6f * k, 8.4f * k); lineTo(2.4f * k, 8.4f * k); close() }
    drawPath(tri, Color(0xFF58C9A1), style = Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round))
    drawCircle(Color(0xFFFF6B6B), 3.4f * k, Offset(18f * k, 5.6f * k), style = Stroke(w))
    val c = Color(0xFF6FA3FF)
    drawLine(c, Offset(2.8f * k, 15.2f * k), Offset(9.2f * k, 21.6f * k), w, StrokeCap.Round)
    drawLine(c, Offset(9.2f * k, 15.2f * k), Offset(2.8f * k, 21.6f * k), w, StrokeCap.Round)
    drawRoundRect(Color(0xFFF08CC8), Offset(14.8f * k, 15.2f * k), Size(6.4f * k, 6.4f * k), CornerRadius(1f * k), style = Stroke(w))
}

/** The Claude spark: twelve rays of two lengths around a small gap at the centre, in Claude's orange. */
private fun DrawScope.claudeSpark(k: Float) {
    val orange = Color(0xFFD97757)
    val c = Offset(12f * k, 12f * k)
    for (i in 0 until 12) {
        val a = i * PI / 6
        val r1 = (if (i % 2 == 0) 10.8f else 8.2f) * k
        val r0 = 2.6f * k
        val dx = cos(a).toFloat()
        val dy = sin(a).toFloat()
        drawLine(orange, Offset(c.x + r0 * dx, c.y + r0 * dy), Offset(c.x + r1 * dx, c.y + r1 * dy), 2.3f * k, StrokeCap.Round)
    }
}
