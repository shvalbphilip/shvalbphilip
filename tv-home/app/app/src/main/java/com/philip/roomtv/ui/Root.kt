package com.philip.roomtv.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import com.philip.roomtv.APP_BY_ID
import com.philip.roomtv.RoomTv
import com.philip.roomtv.sheetRows
import kotlinx.coroutines.delay

/** Picks the screen to draw, and keeps the clock, the idle timer and the slideshow going. */
@Composable
fun RoomTvRoot(s: RoomTv) {
    LaunchedEffect(Unit) {
        while (true) { s.now = System.currentTimeMillis(); s.checkIdle(); delay(3_000) }
    }
    LaunchedEffect(s.screen, s.ts("saverEvery")) {
        while (s.screen == "saver") { delay(s.slideEveryMs()); s.nextSlide() }
    }
    DesignCanvas {
        if (s.screen == "saver") {
            SaverScreen(s)
            return@DesignCanvas
        }
        // Brightness previews live on the whole screen, as the prototype's filter: brightness() did.
        val glow = .7f + s.ti("brightness") * .006f
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = glow.coerceIn(.7f, 1f) }) {
            Scene(s.scene)
            // Screens change with a quick fade and a gentle zoom, as on Apple TV. The landscape behind stays put.
            AnimatedContent(
                targetState = s.screen,
                transitionSpec = {
                    (fadeIn(tween(250)) + scaleIn(tween(250), initialScale = 0.97f)) togetherWith
                        (fadeOut(tween(150)) + scaleOut(tween(150), targetScale = 1.02f))
                },
                label = "screen"
            ) { screen ->
                Box(Modifier.fillMaxSize()) {
                    when (screen) {
                        "home" -> HomeScreen(s)
                        "weather" -> WeatherScreen(s)
                        "apps" -> AppsScreen(s)
                        "inputs" -> InputsScreen(s)
                        "settings" -> SettingsScreen(s)
                        "android" -> AndroidScreen(s)
                        "info" -> InfoScreen(s)
                        "remotemap" -> RemoteMapScreen(s)
                        "quick" -> ControlCenterScreen(s)
                        "sentence" -> SentenceScreen(s)
                        "claude" -> ClaudeScreen(s)
                        "soundc", "send", "notifs", "game" -> PanelScreen(s, screen)
                    }
                }
            }
            s.pick?.let { p -> SheetPanel(p.title, p.sub, p.options.map { it to (if (it == p.current) "✓" else "") }, s.pi2) }
            s.sheet?.let { id ->
                val app = APP_BY_ID[id]
                SheetPanel(app?.name ?: id, if (id in s.dock) "On your Home screen" else "In All apps", s.sheetRows().map { it.label to "" }, s.si)
            }
            Toast(s.toast)
        }
    }
}
