package com.philip.roomtv.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.philip.roomtv.APPS
import com.philip.roomtv.CLAUDE_ASKS
import com.philip.roomtv.RoomTv
import com.philip.roomtv.Row as RowItem
import com.philip.roomtv.S_APPS
import com.philip.roomtv.S_OFF
import com.philip.roomtv.S_VOL

@Composable
fun BoxScope.WeatherScreen(s: RoomTv) {
    if (s.offline) Shade()
    val wx = s.weather()
    Page {
        Header("Weather", s.clockText())
        if (s.offline) {
            Column(Modifier.height(760.dp), verticalArrangement = Arrangement.spacedBy(22.dp, Alignment.CenterVertically)) {
                Txt("Can’t reach the weather right now.", 96, weight = 500, display = true, ls = -.02f, lh = 1.02f)
                Txt("Home hides the weather until it’s back, so you never see an old number.", 34, weight = 400, color = Nt.Soft)
                Box(Modifier.height(76.dp).surface(38.dp, Nt.Focus, edge = false).padding(horizontal = 36.dp), contentAlignment = Alignment.Center) {
                    Txt("OK · Try again", 28, weight = 700, color = Nt.OnFocus)
                }
            }
        } else {
            Row(Modifier.padding(top = 20.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(44.dp)) {
                Txt(wx.temp, 260, weight = 300, display = true, ls = -.05f, lh = .86f, tnum = true, oneLine = true)
                Column {
                    Txt(wx.city, 76, weight = 700, ls = -.02f, lh = 1f)
                    Txt("${wx.cond}, ${wx.hl}", 36, weight = 500, modifier = Modifier.padding(top = 12.dp))
                    Txt("Feels like ${wx.feels} · Humidity ${wx.hum} · Wind ${wx.wind}", 30, weight = 500, color = Nt.Soft, modifier = Modifier.padding(top = 6.dp))
                }
            }
            Row(Modifier.padding(top = 38.dp).fillMaxWidth().surface(26.dp, Nt.GlassStrong).padding(horizontal = 14.dp, vertical = 34.dp)) {
                wx.hours.forEach { h ->
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        Txt(h.t, 32, weight = 500, color = Nt.Soft, oneLine = true)
                        WeatherIcon(if (h.cloud) "cloud" else "moon", Modifier.size(58.dp))
                        Txt(h.v, 32, oneLine = true)
                    }
                }
            }
            Row(Modifier.padding(top = 20.dp).fillMaxWidth().surface(26.dp, Nt.GlassStrong).padding(horizontal = 14.dp, vertical = 30.dp)) {
                wx.days.forEach { d ->
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Txt(d.n, 32, oneLine = true)
                        Txt(d.hi, 32, oneLine = true)
                        Txt(d.lo, 32, weight = 500, color = Nt.Soft, oneLine = true)
                    }
                }
            }
        }
    }
    BackBar("Back" to "Home", null to "Simulated weather")
    if (!s.offline) {
        Box(Modifier.align(Alignment.BottomEnd).padding(end = 96.dp, bottom = 34.dp).height(66.dp).surface(33.dp, Nt.Focus, edge = false).padding(horizontal = 30.dp), contentAlignment = Alignment.Center) {
            Txt("OK · Change city", 25, weight = 700, color = Nt.OnFocus)
        }
    }
}

/** `.g`: a wide app or input card in a grid. */
@Composable
private fun GridCard(mono: String, name: String, where: String, on: Boolean, banner: ImageBitmap?, modifier: Modifier) {
    val ink = if (on) Nt.OnFocus else Nt.Ink
    Row(
        modifier.scale(focusScale(on, 1.04f)).height(150.dp).surface(24.dp, focusColor(on, Nt.GlassStrong)).padding(horizontal = 18.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        Box(Modifier.size(72.dp).clip(RoundedCornerShape(20.dp)).background(if (on) Color(16, 22, 34, 31) else Color(255, 255, 255, 33)), contentAlignment = Alignment.Center) {
            Txt(mono, 30, weight = 700, display = true, color = ink, oneLine = true)
            if (banner != null) Image(banner, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
        Column {
            Txt(name, 28, weight = 700, lh = 1.1f, color = ink)
            Txt(where, 21, weight = 500, color = if (on) ink else Nt.Soft, modifier = Modifier.padding(top = 5.dp))
        }
    }
}

@Composable
private fun <T> Grid(items: List<T>, cols: Int, cell: @Composable (T, Int, Modifier) -> Unit) {
    Column(Modifier.padding(top = 30.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        items.chunked(cols).forEachIndexed { r, line ->
            Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                line.forEachIndexed { c, it -> cell(it, r * cols + c, Modifier.weight(1f)) }
                repeat(cols - line.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
fun BoxScope.AppsScreen(s: RoomTv) {
    Shade()
    Page {
        Header("All apps", s.clockText())
        Grid(APPS, 5) { a, i, m ->
            val banner = remember(a.id) { s.sys.banner(a.pkg) }
            GridCard(a.mono, a.name, a.where, s.gi == i, banner, m)
        }
    }
    BackBar("OK" to "Open", "≡" to "Options", "Back" to "Home")
}

@Composable
fun BoxScope.InputsScreen(s: RoomTv) {
    Shade()
    Page {
        Header("Inputs", s.clockText())
        Grid(s.inputs(), 3) { x, i, m -> GridCard(x.mono, x.name, x.where, s.li == i, null, m) }
    }
    BackBar("OK" to "Switch", "Back" to "Home")
}

@Composable
fun BoxScope.SentenceScreen(s: RoomTv) {
    Shade()
    Page {
        Header("One Sentence", s.clockText())
        Column(Modifier.height(800.dp), verticalArrangement = Arrangement.spacedBy(42.dp, Alignment.CenterVertically)) {
            listOf(Triple("Open", S_APPS[s.sa], ""), Triple("at", S_VOL[s.sv], "volume,"), Triple("and turn off", S_OFF[s.so], "")).forEachIndexed { i, (before, word, after) ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(26.dp)) {
                    Txt(before, 104, weight = 300, display = true, ls = -.03f, lh = 1f, oneLine = true)
                    val on = s.slot == i
                    Box(Modifier.height(146.dp).surface(26.dp, focusColor(on, Nt.GlassStrong)).padding(horizontal = 30.dp), contentAlignment = Alignment.Center) {
                        Txt(word, 104, weight = 700, display = true, ls = -.03f, lh = 1f, color = if (on) Nt.OnFocus else Nt.Ink, oneLine = true)
                    }
                    if (after.isNotEmpty()) Txt(after, 104, weight = 300, display = true, ls = -.03f, lh = 1f, oneLine = true)
                }
            }
        }
    }
    BackBar("◀ ▶" to "Word", "▲ ▼" to "Change", "Back" to "Settings")
    Box(Modifier.align(Alignment.BottomEnd).padding(end = 96.dp, bottom = 34.dp).height(80.dp).surface(40.dp, Nt.Focus, edge = false).padding(horizontal = 40.dp), contentAlignment = Alignment.Center) {
        Txt("OK · Do it", 30, weight = 700, color = Nt.OnFocus)
    }
}

@Composable
fun BoxScope.ClaudeScreen(s: RoomTv) {
    Shade()
    val wx = s.weather()
    val asked = s.cAsked?.let { CLAUDE_ASKS[it] }
    val question = when { asked == null -> "Hello, Philip."; asked.voice -> "You pressed Talk"; else -> asked.q }
    val answer = when {
        asked == null -> "What can I help with?"
        s.cThinking -> if (asked.voice) "Listening…" else "Thinking…"
        asked.weather -> "Tomorrow in ${wx.city}: high ${wx.days[0].hi}, low ${wx.days[0].lo}."
        asked.voice -> "Voice isn’t connected in this prototype yet. Pick a question for now."
        else -> asked.a
    }
    Page {
        Header("Ask Claude", s.clockText())
        Row(Modifier.padding(top = 40.dp).height(760.dp), horizontalArrangement = Arrangement.spacedBy(64.dp)) {
            Column(Modifier.weight(1f).fillMaxSize(), verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically)) {
                Txt(question, 32, color = Nt.Soft)
                Txt(answer, 68, weight = 400, display = true, ls = -.02f, lh = 1.12f, color = if (s.cThinking) Nt.Soft else Nt.Ink)
                if (!s.cThinking && asked?.did == "timer") {
                    Box(Modifier.surface(30.dp, Nt.GlassStrong).padding(horizontal = 24.dp, vertical = 12.dp)) { Txt("Sleep timer: at midnight", 26) }
                }
            }
            Column(
                Modifier.width(640.dp).align(Alignment.CenterVertically).surface(28.dp, Nt.GlassStrong).padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                CLAUDE_ASKS.forEachIndexed { i, x -> SettingRow(RowItem(x.q), s.ki == i) }
            }
        }
    }
    BackBar("▲ ▼" to "Choose", "OK" to "Ask", "Back" to "Home", null to "Simulated: these answers are written in advance")
}

@Suppress("unused")
private val center = TextAlign.Center
