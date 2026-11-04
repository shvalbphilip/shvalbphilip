package com.philip.roomtv.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.LinearEasing
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp
import com.philip.roomtv.RoomTv

/**
 * The slideshow. The 14 photos take turns, each one slowly growing a little (the Ken Burns drift from
 * nature.css), with the clock and weather at the bottom left and the monkey asleep on the right.
 */
@Composable
fun BoxScope.SaverScreen(s: RoomTv) {
    val t = rememberInfiniteTransition(label = "kb")
    val zoom by t.animateFloat(1f, 1.1f, infiniteRepeatable(tween(40_000, easing = LinearEasing), RepeatMode.Reverse), label = "zoom")
    // The photos take turns from today's one, each with the slow zoom (a layer scale, so nothing is redrawn).
    val shown = (photoOfDay() + s.slide) % PHOTOS.size
    PhotoScene(shown, Modifier.fillMaxSize().graphicsLayer { scaleX = zoom; scaleY = zoom })
    // Each slide change fades up from black over 1.6 seconds.
    val veil = remember { Animatable(0f) }
    LaunchedEffect(s.slide) { veil.snapTo(1f); veil.animateTo(0f, tween(1600)) }
    Box(Modifier.fillMaxSize().graphicsLayer { alpha = veil.value }.background(Color.Black))
    Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(480.dp).background(Brush.verticalGradient(listOf(Color.Transparent, Color(6, 9, 16, 179)))))
    if (s.tb("saverInfo")) {
        val wx = s.weather()
        Column(Modifier.align(Alignment.BottomStart).padding(start = 96.dp, bottom = 70.dp)) {
            Txt(s.clockText(), 230, weight = 300, display = true, ls = -.04f, lh = .95f, tnum = true, oneLine = true)
            Txt("${wx.city} · ${wx.temp} · ${wx.cond}", 38, weight = 500, modifier = Modifier.padding(top = 14.dp), oneLine = true)
        }
    }
    if (s.tb("saverBuddy")) Monkey(asleep = true, modifier = Modifier.align(Alignment.BottomEnd).padding(end = 96.dp, bottom = 110.dp).size(110.dp))
    Txt("Photo: ${PHOTOS[shown].by} on Unsplash", 22, weight = 500, color = Nt.Soft, modifier = Modifier.align(Alignment.BottomEnd).padding(end = 96.dp, bottom = 54.dp))
}
