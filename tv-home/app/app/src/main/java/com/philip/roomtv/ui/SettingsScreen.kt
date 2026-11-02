package com.philip.roomtv.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.philip.roomtv.ANDROID
import com.philip.roomtv.CATS
import com.philip.roomtv.HUB_MAIN
import com.philip.roomtv.HUB_MORE
import com.philip.roomtv.REMOTE_MAP
import com.philip.roomtv.RoomTv
import com.philip.roomtv.Row as RowItem
import com.philip.roomtv.infoFor
import com.philip.roomtv.rowsFor
import com.philip.roomtv.win

@Composable
fun BoxScope.SettingsScreen(s: RoomTv) {
    Shade(soft = true)
    val cat = CATS[s.ci]
    val rows = s.rowsFor(cat.id)
    val hub = s.col == "nav"
    val title = if (!hub) cat.name else if (s.hubPage == 1) "More settings" else "Settings"
    Page {
        Header(title, s.clockText())
        if (hub) {
            val ids = if (s.hubPage == 0) HUB_MAIN else HUB_MORE
            val cols = if (s.hubPage == 0) 3 else 4
            val rowH = if (s.hubPage == 0) 244.dp else 178.dp
            Column(Modifier.padding(top = 30.dp), verticalArrangement = Arrangement.spacedBy(22.dp)) {
                ids.chunked(cols).forEachIndexed { r, line ->
                    Row(horizontalArrangement = Arrangement.spacedBy(22.dp)) {
                        line.forEachIndexed { c, id ->
                            val i = r * cols + c
                            HubCard(if (id == "more") "More settings" else CATS.first { it.id == id }.name, s.hubSummary(id), s.hubIdx == i, s.hubPage == 1, Modifier.weight(1f).height(rowH))
                        }
                        repeat(cols - line.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        } else {
            val size = 7
            val start = win(s.ri, rows.size, size)
            Column(
                Modifier.padding(top = 18.dp).width(1320.dp).align(Alignment.CenterHorizontally).surface(32.dp, Nt.GlassStrong).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Txt(cat.about, 28, weight = 400, color = Nt.Soft, modifier = Modifier.padding(start = 28.dp, end = 28.dp, bottom = 12.dp))
                rows.drop(start).take(size).forEachIndexed { n, r ->
                    val i = start + n
                    SettingRow(r, s.ri == i, big = true, pct = r.slider?.let { s.ti(it) } ?: 0)
                }
                if (start + size < rows.size) Txt("▼ More", 22, color = Nt.Soft, modifier = Modifier.padding(start = 28.dp, top = 4.dp))
            }
        }
    }
    val row = rows.getOrNull(minOf(s.ri, rows.size - 1))
    val slider = !hub && row?.slider != null
    BackBar(
        (if (hub) "◀ ▲ ▼ ▶" else "▲ ▼") to "Move",
        (if (slider) "◀ ▶" else "OK") to (if (slider) "Adjust" else if (hub) "Open" else "Change"),
        "Back" to (if (hub && s.hubPage == 0) "Home" else "Settings"),
        null to "Simulated: nothing changes on the TV"
    )
}

@Composable
private fun HubCard(name: String, sum: String, on: Boolean, small: Boolean, modifier: Modifier) {
    val ink = if (on) Nt.OnFocus else Nt.Ink
    Column(
        modifier.scale(focusScale(on, 1.03f)).surface(30.dp, focusColor(on, Nt.GlassStrong, 150))
            .padding(horizontal = if (small) 26.dp else 32.dp, vertical = if (small) 20.dp else 26.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.Bottom)
    ) {
        Txt(name, if (small) 36 else 50, weight = 500, display = true, ls = -.02f, lh = 1.02f, color = ink)
        Txt(sum, if (small) 23 else 27, weight = 500, lh = 1.2f, color = if (on) ink else Nt.Soft)
    }
}

@Composable
fun BoxScope.AndroidScreen(s: RoomTv) {
    Shade()
    val node = ANDROID.getValue(s.aStack.last())
    val size = 8
    val start = win(s.aIdx, node.rows.size, size)
    Page {
        Header(node.title, s.clockText())
        Txt(s.aStack.joinToString(" › ") { ANDROID.getValue(it).title }, 25, weight = 400, color = Nt.Soft, modifier = Modifier.padding(top = 8.dp))
        Column(
            Modifier.padding(top = 18.dp).fillMaxWidth().height(760.dp).surface(28.dp, Nt.GlassStrong).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            node.rows.drop(start).take(size).forEachIndexed { n, r ->
                val i = start + n
                val on = r.on?.let { s.adv[it] as? Boolean ?: r.d }
                val value = when {
                    r.opts != null -> r.opts[s.adv["o:" + r.l] as? Int ?: 0]
                    r.v != null -> r.v
                    r.to != null || r.info != null || r.go != null -> "›"
                    else -> ""
                }
                SettingRow(RowItem(r.l, r.n, value, toggle = on), s.aIdx == i)
            }
            Spacer(Modifier.weight(1f))
            val more = if (start + size < node.rows.size) "▼ More" else if (start > 0) "▲ More" else ""
            if (more.isNotEmpty()) Txt(more, 22, color = Nt.Soft, modifier = Modifier.padding(horizontal = 26.dp, vertical = 6.dp))
        }
    }
    BackBar("▲ ▼" to "Move", "OK" to "Open or change", "Back" to "Up one level", null to "Simulated: on the TV these open Android’s own pages")
}

@Composable
fun BoxScope.InfoScreen(s: RoomTv) {
    Shade()
    val info = s.infoFor(s.infoId ?: "device")
    Page {
        Header(info.title, s.clockText())
        Txt(info.sub, 25, weight = 400, color = Nt.Soft, modifier = Modifier.padding(top = 8.dp))
        Row(Modifier.padding(top = 22.dp).height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(22.dp)) {
            info.groups.forEach { g ->
                Column(Modifier.weight(1f).fillMaxHeight().surface(24.dp, Nt.GlassStrong).padding(horizontal = 26.dp, vertical = 22.dp)) {
                    Txt(g.title, 26, weight = 700, color = Nt.Soft, modifier = Modifier.padding(bottom = 10.dp))
                    g.items.forEach { (k, v) -> InfoLine(k, v) }
                }
            }
        }
        Row(Modifier.padding(top = 22.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            info.acts.forEachIndexed { i, a -> PillButton(a, s.ia == i) }
        }
    }
    BackBar("Back" to "Return", null to "Simulated: real values come from the TV")
}

@Composable
private fun InfoLine(k: String, v: String, size: Int = 24, pad: Int = 9) {
    Column {
        Box(Modifier.fillMaxWidth().height(1.dp).background(Nt.Hairline))
        Row(Modifier.fillMaxWidth().padding(vertical = pad.dp), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Txt(k, size, modifier = Modifier.weight(1f))
            Txt(v, size, weight = 500, color = Nt.Soft, tnum = true, align = TextAlign.End)
        }
    }
}

@Composable
private fun RemoteKey(text: String, modifier: Modifier = Modifier, wide: Boolean = false) {
    Box(
        modifier.height(48.dp).let { if (wide) it.width(96.dp) else it.width(64.dp) }
            .clip(RoundedCornerShape(if (wide) 24.dp else 12.dp)).background(Color(255, 255, 255, 31)).padding(horizontal = 8.dp),
        contentAlignment = Alignment.Center
    ) { Txt(text, 18, oneLine = true) }
}

@Composable
fun BoxScope.RemoteMapScreen(s: RoomTv) {
    Shade()
    Page {
        Header("Remote map", s.clockText())
        Row(Modifier.padding(top = 20.dp).heightIn(min = 800.dp), horizontalArrangement = Arrangement.spacedBy(50.dp)) {
            Column(
                Modifier.width(330.dp).height(800.dp).clip(RoundedCornerShape(50.dp)).background(Color(0xFF0B0F18))
                    .border(2.dp, Nt.Edge, RoundedCornerShape(50.dp)).padding(horizontal = 18.dp, vertical = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                RemoteKey("Mic", wide = true)
                Box(Modifier.size(174.dp).clip(RoundedCornerShape(87.dp)).background(Color(255, 255, 255, 20))) {
                    Txt("▲", 20, modifier = Modifier.align(Alignment.TopCenter).padding(top = 18.dp))
                    Txt("◀", 20, modifier = Modifier.align(Alignment.CenterStart).padding(start = 18.dp))
                    Txt("OK", 20, weight = 700, modifier = Modifier.align(Alignment.Center))
                    Txt("▶", 20, modifier = Modifier.align(Alignment.CenterEnd).padding(end = 18.dp))
                    Txt("▼", 20, modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 18.dp))
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) { RemoteKey("Back", Modifier.weight(1f)); RemoteKey("Home", Modifier.weight(1f)) }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    (1..9).chunked(3).forEach { line ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) { line.forEach { RemoteKey(it.toString(), Modifier.weight(1f)) } }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    listOf(0xFFE5484D, 0xFF30A46C, 0xFFF5B400, 0xFF3B82F6).forEach { Box(Modifier.size(44.dp, 16.dp).clip(RoundedCornerShape(8.dp)).background(Color(it))) }
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) { RemoteKey("Netflix", Modifier.weight(1f)); RemoteKey("YouTube", Modifier.weight(1f)) }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) { RemoteKey("Prime", Modifier.weight(1f)); RemoteKey("YT Music", Modifier.weight(1f)) }
                }
            }
            Column(Modifier.weight(1f).align(Alignment.CenterVertically).surface(24.dp, Nt.GlassStrong).padding(horizontal = 30.dp, vertical = 14.dp)) {
                REMOTE_MAP.forEach { (k, v) -> InfoLine(k, v, size = 27, pad = 13) }
            }
        }
    }
    BackBar("Back" to "Return", null to "“To test” means it depends on what the TV lets the app see")
}
