package com.philip.roomtv.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.philip.roomtv.EQ_BANDS
import com.philip.roomtv.RoomTv
import com.philip.roomtv.SOUND_EQ
import com.philip.roomtv.panelRows
import com.philip.roomtv.win

/** Sound centre, Send to TV, Notifications and the Game bar share one layout: rows on one side, a note on the other. */
@Composable
fun BoxScope.PanelScreen(s: RoomTv) {
    val id = s.screen
    val game = id == "game"
    if (game) {
        Box(Modifier.fillMaxSize().background(Brush.linearGradient(listOf(Color(0xFF132A4A), Color(0xFF07101F))))) {
            Txt("PlayStation 5 picture on HDMI 1", 34, weight = 500, color = Nt.Soft, modifier = Modifier.padding(start = 96.dp, top = 190.dp))
        }
        if (s.tb("crosshair")) Box(Modifier.align(Alignment.Center).size(44.dp).border(3.dp, Nt.Live, CircleShape))
    } else Shade()
    val rows = s.panelRows(id)
    val size = 8
    val start = win(s.pr, rows.size, size)
    val title = mapOf("soundc" to "Sound centre", "send" to "Send to TV", "notifs" to "Notifications", "game" to "Game bar").getValue(id)
    val reversed = game
    Page {
        Header(title, s.clockText())
        Row(Modifier.padding(top = 30.dp).height(790.dp), horizontalArrangement = Arrangement.spacedBy(44.dp)) {
            val rowsBox: @Composable () -> Unit = {
                Column(
                    Modifier.width(if (reversed) 760.dp else 1040.dp).fillMaxHeight()
                        .surface(28.dp, if (reversed) Nt.Sheet else Nt.GlassStrong).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    rows.drop(start).take(size).forEachIndexed { n, r ->
                        val i = start + n
                        SettingRow(r, s.pr == i, pct = r.slider?.let { s.ti(it) } ?: 0)
                    }
                    if (id == "notifs" && rows.isEmpty()) {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Txt("You’re all caught up.", 56, weight = 400, display = true) }
                    }
                    if (start + size < rows.size) Txt("▼ More", 22, color = Nt.Soft, modifier = Modifier.padding(horizontal = 26.dp, vertical = 6.dp))
                }
            }
            val sideBox: @Composable () -> Unit = {
                Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically)) {
                    when (id) {
                        "soundc" -> {
                            Txt("Equaliser preview: " + s.ts("soundMode"), 30, weight = 700)
                            val eq = SOUND_EQ[s.ts("soundMode")] ?: SOUND_EQ.getValue("Standard")
                            Row(Modifier.height(350.dp).padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                                EQ_BANDS.forEachIndexed { i, f ->
                                    Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Box(Modifier.weight(1f).width(18.dp).clip(RoundedCornerShape(9.dp)).background(Color(255, 255, 255, 46)), contentAlignment = Alignment.BottomCenter) {
                                            Box(Modifier.fillMaxWidth().fillMaxHeight(eq[i] / 100f).background(Nt.Ink))
                                        }
                                        Txt(f, 20, color = Nt.Soft, oneLine = true)
                                    }
                                }
                            }
                            Txt("Android doesn’t officially allow one equaliser over every app, so assume this can’t reach the TV’s speakers or HDMI. Modes, Dolby and lip-sync open the TV’s own sound page.", 27, weight = 400, lh = 1.35f, color = Nt.Soft)
                        }
                        "send" -> {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                Box(Modifier.size(16.dp).clip(CircleShape).background(Nt.Live))
                                Txt("Ready to receive", 30)
                            }
                            Txt(s.ts("name"), 78, weight = 500, display = true, ls = -.02f, lh = 1.02f)
                            Txt("Look for this name on your phone or Mac. The right app takes over when something arrives.", 27, weight = 400, lh = 1.35f, color = Nt.Soft)
                        }
                        "game" -> {
                            Txt("What the TV lets us read", 30, weight = 700)
                            Txt("Input: HDMI 1. PlayStation 5: on.", 27, weight = 400, lh = 1.35f, color = Nt.Soft)
                            Txt("What it doesn’t", 30, weight = 700, modifier = Modifier.padding(top = 26.dp))
                            Txt("Resolution, refresh rate, HDR, VRR and ALLM can’t be read through a public Android route.", 27, weight = 400, lh = 1.35f, color = Nt.Soft)
                        }
                        else -> Txt("Needs a one-time permission over the cable connection, with your OK.", 27, weight = 400, lh = 1.35f, color = Nt.Soft)
                    }
                }
            }
            if (reversed) { sideBox(); rowsBox() } else { rowsBox(); sideBox() }
        }
    }
    BackBar("▲ ▼" to "Move", "OK" to "Choose", "Back" to "Home", null to "Simulated")
    Spacer(Modifier)
}
