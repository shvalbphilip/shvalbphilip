package com.philip.roomtv.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.philip.roomtv.APP_BY_ID
import com.philip.roomtv.RoomTv

@Composable
fun BoxScope.HomeScreen(s: RoomTv) {
    val wx = s.weather()
    if (s.showWx && !s.offline) {
        val on = s.zone == "wx"
        val ink = if (on) Nt.OnFocus else Nt.Ink
        Row(
            Modifier.offset(84.dp, 42.dp).surface(32.dp, focusColor(on, androidx.compose.ui.graphics.Color.Transparent, 180), edge = false)
                .padding(start = 12.dp, top = 12.dp, bottom = 12.dp, end = 34.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(30.dp)
        ) {
            Txt(wx.temp, 200, weight = 300, display = true, ls = -.04f, lh = 1f, tnum = true, color = ink, oneLine = true)
            Column {
                Txt(wx.city, 64, weight = 700, ls = -.01f, lh = 1.05f, color = ink, oneLine = true)
                Txt(wx.cond, 34, weight = 500, color = ink, modifier = Modifier.padding(top = 8.dp), oneLine = true)
                Txt(wx.hl, 30, weight = 500, color = if (on) ink else Nt.Soft, modifier = Modifier.padding(top = 2.dp), oneLine = true)
            }
        }
    }

    Column(Modifier.align(Alignment.TopEnd).padding(top = 54.dp, end = 96.dp), horizontalAlignment = Alignment.End) {
        Txt(s.clockText(), 110, weight = 300, display = true, ls = -.03f, lh = 1f, tnum = true, oneLine = true)
        Txt(s.dateText(), 29, weight = 500, modifier = Modifier.padding(top = 6.dp), oneLine = true)
    }

    Column(Modifier.align(Alignment.BottomStart).padding(start = 80.dp, end = 80.dp, bottom = 44.dp).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(30.dp)) {
        val focused = if (s.zone == "apps") s.dock.getOrNull(s.ai)?.let { APP_BY_ID[it] } else null
        if (s.tb("shelfOn") && focused != null) {
            Column {
                Txt(focused.where, 24, color = Nt.Soft)
                Txt(focused.name, 96, weight = 500, display = true, ls = -.03f, lh = 1f)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
            s.dockItems().forEachIndexed { i, id ->
                DockTile(s, id, i, on = s.zone == "apps" && s.ai == i, moving = s.moving && s.ai == i)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            s.homeActs().forEachIndexed { i, p -> PillButton(p.name, s.zone == "acts" && s.pi == i, live = p.live) }
        }
    }

    if (s.helper) Monkey(asleep = false, modifier = Modifier.align(Alignment.BottomEnd).padding(end = 96.dp, bottom = 44.dp).size(68.dp))
}

@Composable
private fun DockTile(s: RoomTv, id: String, i: Int, on: Boolean, moving: Boolean) {
    val app = APP_BY_ID[id]
    val name = app?.name ?: "All apps"
    val mono = app?.mono ?: "+"
    val banner = remember(id) { app?.let { s.sys.banner(it.pkg) } }
    val lift = animateFloatAsState(if (on) 1f else 0f, tween(300, easing = Spring), label = "lift").value
    Column(Modifier.width(158.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(
            Modifier
                .graphicsLayer { translationY = -8.dp.toPx() * lift; scaleX = 1f + .14f * lift; scaleY = 1f + .14f * lift }
                .drawBehind {
                    if (moving) {
                        val g = 8.dp.toPx() + 2.dp.toPx()
                        drawRoundRect(
                            Nt.Focus, Offset(-g, -g), Size(size.width + 2 * g, size.height + 2 * g), CornerRadius(26.dp.toPx()),
                            style = Stroke(4.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(12f, 8f)))
                        )
                    }
                }
                .size(158.dp, 95.dp)
                .surface(18.dp, focusColor(on, Nt.Glass)),
            contentAlignment = Alignment.Center
        ) {
            Txt(mono, 38, weight = 700, display = true, ls = -.03f, color = if (on) Nt.OnFocus else Nt.Ink, oneLine = true)
            if (app != null) Txt((i + 1).toString(), 20, color = if (on) Nt.OnFocus else Nt.Ink,
                modifier = Modifier.align(Alignment.TopStart).padding(start = 10.dp, top = 6.dp).alpha(.8f))
            if (banner != null) Image(banner, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        }
        Txt(name, 22, lh = 1.1f, align = TextAlign.Center, oneLine = true)
    }
}
