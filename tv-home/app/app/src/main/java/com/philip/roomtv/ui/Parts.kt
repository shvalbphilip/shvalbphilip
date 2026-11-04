package com.philip.roomtv.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.philip.roomtv.Row as RowItem

/** The spring that focus uses everywhere: cubic-bezier(.3, 1.5, .6, 1). */
val Spring = CubicBezierEasing(.3f, 1.5f, .6f, 1f)

/**
 * Every panel, card and button goes through here. Translucent ones get a glass finish: a soft sheen across the top,
 * and a rim that catches light on the top-left edge and fades away round the bottom-right. Solid fills (the focus
 * colour) stay solid. Real background blur is left out on purpose: this TV's graphics chip can't afford it.
 */
fun Modifier.surface(radius: Dp, color: Color, edge: Boolean = true): Modifier {
    val shape = RoundedCornerShape(radius)
    val glass = edge && color.alpha < 0.95f
    val rim = Brush.linearGradient(
        0f to Color.White.copy(alpha = 0.55f), 0.35f to Color.White.copy(alpha = 0.10f),
        0.7f to Color.White.copy(alpha = 0.04f), 1f to Color.White.copy(alpha = 0.28f),
        start = Offset.Zero, end = Offset(600f, 600f)
    )
    val sheen = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.16f), Color.White.copy(alpha = 0.03f), Color.Transparent))
    // No clip here: rounded clipping on every tile was one of the costs on this TV. Shapes are drawn rounded instead.
    return this.background(color, shape)
        .let { if (glass) it.background(sheen, shape) else it }
        .let { if (glass) it.border(1.5.dp, rim, shape) else if (edge) it.border(1.dp, Nt.Edge, shape) else it }
}

@Composable
fun focusScale(on: Boolean, to: Float, ms: Int = 240): Float =
    animateFloatAsState(if (on) to else 1f, spring(dampingRatio = 0.55f, stiffness = 420f), label = "scale").value

@Composable
fun focusColor(on: Boolean, off: Color, ms: Int = 160): Color =
    animateColorAsState(if (on) Nt.Focus else off, tween(ms), label = "bg").value

@Composable
fun Shade(soft: Boolean = false) = Box(Modifier.fillMaxSize().background(if (soft) Nt.ShadeSoft else Nt.Shade))

/** `.page`: the padded area every full page sits in. */
@Composable
fun Page(content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxSize().padding(horizontal = 96.dp, vertical = 54.dp), content = content)

/** `.hd`: page title on the left, clock on the right. */
@Composable
fun Header(title: String, clock: String) {
    Row(Modifier.fillMaxWidth().height(84.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.Top) {
        Txt(title, 66, weight = 500, display = true, ls = -.02f, lh = 1f, oneLine = true)
        Txt(clock, 52, weight = 300, display = true, tnum = true, oneLine = true, modifier = Modifier.padding(top = 6.dp))
    }
}

@Composable
fun Kbd(text: String) {
    Box(Modifier.height(38.dp).clip(RoundedCornerShape(9.dp)).background(Nt.GlassStrong).padding(horizontal = 12.dp), contentAlignment = Alignment.Center) {
        Txt(text, 22, weight = 700, oneLine = true)
    }
}

/** `.back`: the key hints along the bottom. A null key shows the words alone. */
@Composable
fun BoxScope.BackBar(vararg items: Pair<String?, String>) {
    Row(Modifier.align(Alignment.BottomStart).padding(start = 96.dp, bottom = 46.dp), horizontalArrangement = Arrangement.spacedBy(30.dp), verticalAlignment = Alignment.CenterVertically) {
        items.forEach { (key, words) ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                if (key != null) Kbd(key)
                Txt(words, 24, color = Nt.Soft, oneLine = true)
            }
        }
    }
}

@Composable
fun Toggle(on: Boolean, focused: Boolean) {
    val track = when {
        focused && on -> Nt.SwitchOnFocused
        focused -> Nt.SwitchOffFocused
        on -> Nt.SwitchOn
        else -> Nt.SwitchOff
    }
    val knob by animateDpAsState(if (on) 36.dp else 4.dp, tween(180), label = "knob")
    Box(Modifier.size(72.dp, 40.dp).clip(RoundedCornerShape(20.dp)).background(track)) {
        Box(Modifier.offset(x = knob, y = 4.dp).size(32.dp).clip(CircleShape).background(Nt.Ink))
    }
}

@Composable
fun SliderBar(pct: Int, focused: Boolean, width: Dp, height: Dp) {
    Box(Modifier.width(width).height(height).clip(RoundedCornerShape(height / 2)).background(if (focused) Nt.TrackFocused else Nt.Track)) {
        Box(Modifier.fillMaxHeight().fillMaxWidth(pct.coerceIn(0, 100) / 100f).background(if (focused) Nt.OnFocus else Nt.Ink))
    }
}

/** `.row`, and the larger `.detail .row` inside Settings pages when [big]. */
@Composable
fun SettingRow(row: RowItem, focused: Boolean, big: Boolean = false, pct: Int = 0) {
    val bg = animateColorAsState(if (focused) Nt.Focus else Color.Transparent, tween(140), label = "row").value
    val ink = if (focused) Nt.OnFocus else Nt.Ink
    val soft = if (focused) Nt.OnFocus else Nt.Soft
    Row(
        Modifier.fillMaxWidth().scale(focusScale(focused, 1.015f)).heightIn(min = if (big) 88.dp else 82.dp).clip(RoundedCornerShape(if (big) 20.dp else 18.dp)).background(bg)
            .padding(horizontal = if (big) 28.dp else 26.dp, vertical = if (big) 12.dp else 14.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(24.dp)
    ) {
        Column(Modifier.weight(1f)) {
            Txt(row.label, if (big) 34 else 29, color = ink)
            if (row.note.isNotEmpty()) Txt(row.note, if (big) 24 else 22, weight = 500, color = soft, modifier = Modifier.padding(top = 3.dp))
        }
        if (row.slider != null) SliderBar(pct, focused, if (big) 420.dp else 320.dp, if (big) 14.dp else 10.dp)
        if (row.toggle != null) Toggle(row.toggle, focused)
        if (row.value.isNotEmpty()) Txt(row.value, if (big) 34 else 29, weight = 500, color = soft, align = TextAlign.End, oneLine = true, modifier = Modifier.widthIn(min = 44.dp))
    }
}

/** `.pill`: a rounded button on Home and on info pages. */
@Composable
fun PillButton(text: String, focused: Boolean, live: Boolean = false) {
    val s = focusScale(focused, 1.06f)
    Row(
        Modifier.scale(s).height(68.dp).surface(34.dp, focusColor(focused, Nt.Glass)).padding(horizontal = 28.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (live) Box(Modifier.size(12.dp).clip(CircleShape).background(if (focused) Nt.SwitchOnFocused else Nt.Live))
        Txt(text, 25, color = if (focused) Nt.OnFocus else Nt.Ink, oneLine = true)
    }
}

/** `.sheet`: the panel that slides in on the right for choices and app options. */
@Composable
fun BoxScope.SheetPanel(title: String, sub: String, rows: List<Pair<String, String>>, index: Int) {
    Column(
        Modifier.align(Alignment.TopEnd).padding(top = 54.dp, bottom = 54.dp, end = 96.dp).width(600.dp).fillMaxHeight()
            .surface(32.dp, Nt.Sheet).padding(44.dp)
    ) {
        Txt(title, 62, weight = 500, display = true, ls = -.02f, lh = 1.02f)
        Txt(sub, 26, weight = 400, color = Nt.Soft, modifier = Modifier.padding(top = 8.dp, bottom = 28.dp))
        rows.forEachIndexed { i, (label, mark) -> SettingRow(RowItem(label, value = mark), i == index) }
    }
}

/** `.toast`: a short message that says what is happening. */
@Composable
fun BoxScope.Toast(text: String) {
    if (text.isEmpty()) return
    Box(Modifier.align(Alignment.TopCenter).padding(top = 54.dp).surface(40.dp, Nt.GlassStrong).padding(horizontal = 36.dp, vertical = 18.dp)) {
        Txt(text, 27, oneLine = true)
    }
}
