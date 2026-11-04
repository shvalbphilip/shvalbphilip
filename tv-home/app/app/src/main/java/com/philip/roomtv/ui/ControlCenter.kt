package com.philip.roomtv.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.philip.roomtv.RoomTv
import com.philip.roomtv.controlItems

private val ICONS = mapOf(
    "film" to "M3 5h18v14H3zM7.5 5v14M16.5 5v14M3 9h4.5M3 12h4.5M3 15h4.5M16.5 9H21M16.5 12H21M16.5 15H21",
    "wifi" to "M3 9a14 14 0 0 1 18 0M6.5 12.5a9 9 0 0 1 11 0M10 16a4 4 0 0 1 4 0M12 19.5h.01",
    "bt" to "M7 7l10 10-5 5V2l5 5L7 17",
    "send" to "M3 18a3 3 0 0 1 3 3M3 13a8 8 0 0 1 8 8M3 8V5h18v14h-6",
    "audio" to "M9 18V6l10-2v12M9 18a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0zM19 16a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0z",
    "input" to "M3 5h18v12H3zM9 21h6M12 8v6M9 11l3 3 3-3",
    "sound" to "M4 9v6h4l5 4V5L8 9zM16.5 9a4 4 0 0 1 0 6M19 6.5a8 8 0 0 1 0 11",
    "picture" to "M3 5h18v14H3zM3 16l5-5 4 4 3-3 6 6",
    "timer" to "M12 8v5l3 2M9 2h6M12 22a8 8 0 1 0 0-16 8 8 0 0 0 0 16z",
    "moon" to "M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z",
    "game" to "M7 7h10a5 5 0 0 1 4.8 6.4l-.8 3a2.5 2.5 0 0 1-4.3 1L14.5 15h-5l-2.2 2.4a2.5 2.5 0 0 1-4.3-1l-.8-3A5 5 0 0 1 7 7zM7 10v3M5.5 11.5h3M16.5 11h.01",
    "bell" to "M6 17V11a6 6 0 0 1 12 0v6l2 2H4zM10 21h4",
    "image" to "M3 18l6-8 4 5 3-3 5 6zM16 7h.01",
    "gear" to "M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1",
    "bright" to "M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5 19 19M5 19l1.5-1.5M17.5 6.5 19 5"
)

/** `.cc-i`: a line icon on a 24-unit grid, stroke 1.8, drawn in the current text colour. */
@Composable
fun LineIcon(name: String, color: Color, modifier: Modifier) {
    val path = remember(name) { svgPath(ICONS.getValue(name)) }
    Canvas(modifier) {
        scale(size.width / 24f, size.height / 24f, pivot = Offset.Zero) {
            drawPath(path, color, style = Stroke(1.8f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

/** The Control center: a 6×4 grid of tiles, 190×206 each with 20px gaps, centred at the top. */
@Composable
fun BoxScope.ControlCenterScreen(s: RoomTv) {
    Shade(soft = true)
    Txt(s.clockText(), 52, weight = 300, display = true, tnum = true, modifier = Modifier.align(Alignment.TopEnd).padding(end = 96.dp, top = 44.dp))
    val gridW = 6 * 190 + 5 * 20
    val left = ((1920 - gridW) / 2).dp
    s.controlItems().forEachIndexed { i, t ->
        val on = s.cc == i
        val x = left + ((t.c - 1) * 210).dp
        val y = (60 + (t.r - 1) * 226).dp
        val w = (t.cs * 190 + (t.cs - 1) * 20).dp
        val h = (t.rs * 206 + (t.rs - 1) * 20).dp
        val bg = animateColorAsState(if (on) Nt.Focus else if (t.on) Nt.Lit else Nt.CcTile, tween(150), label = "cc").value
        val ink = if (on) Nt.OnFocus else Nt.Ink
        val pct = t.slider?.let { s.ti(it) }
        Box(Modifier.offset(x, y).size(w, h).zIndex(if (on) 3f else 1f).scale(focusScale(on, 1.05f, 220)).clip(androidx.compose.foundation.shape.RoundedCornerShape(38.dp)).surface(38.dp, bg)) {
            if (pct != null) {
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().fillMaxHeight(pct / 100f).background(if (on) Color(16, 22, 34, 51) else Color(246, 244, 238, 77)))
            }
            Column(Modifier.fillMaxHeight().padding(22.dp)) {
                LineIcon(t.icon, ink, Modifier.size(48.dp))
                Box(Modifier.weight(1f))
                // Long one-word labels ("Notifications") step down a size so they never break mid-word.
                Txt(t.label, if (t.wide) 34 else if (t.label.length > 11) 21 else 25, weight = 700, ls = -.01f, lh = 1.1f, color = ink)
                val sub = pct?.toString() ?: t.sub
                if (sub.isNotEmpty()) Txt(sub, if (t.wide) 24 else 22, weight = 500, lh = 1.15f, color = ink, modifier = Modifier.padding(top = 4.dp).alpha(.82f))
            }
        }
    }
    BackBar("◀ ▲ ▼ ▶" to "Move", "OK" to "Choose", "▲ ▼" to "On a slider: adjust, ◀ ▶ to leave", "Back" to "Close")
}
