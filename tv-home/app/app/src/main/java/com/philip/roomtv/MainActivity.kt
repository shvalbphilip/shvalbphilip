package com.philip.roomtv

import android.os.Bundle
import android.view.KeyEvent
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.LaunchedEffect
import com.philip.roomtv.ui.RoomTvRoot
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

class MainActivity : ComponentActivity() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private lateinit var tv: RoomTv
    private var okDownAt = 0L
    private var okHeld = false
    private val sounds by lazy { UiSounds() }
    private fun sound(play: UiSounds.() -> Unit) { if (tv.tb("uiSounds")) sounds.play() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        tv = RoomTv(TvSystem(this), Store(this), scope)
        setContent {
            // Home stays awake while the slideshow may still start; once it has run its time, the TV may sleep.
            LaunchedEffect(tv.keepAwake) {
                if (tv.keepAwake) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            RoomTvRoot(tv)
        }
    }

    override fun onResume() {
        super.onResume()
        tv.refreshFromTv()
        tv.lastInput = android.os.SystemClock.uptimeMillis()
    }

    /** Back inside Room TV goes up one level, as the design says; Home is the end of the line. */
    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        // Any press, even one the TV handles itself (volume, mic), counts as someone being there.
        tv.lastInput = android.os.SystemClock.uptimeMillis()
        tv.keepAwake = true
        if (tv.screen == "saver" && keyName(keyCode) == null) tv.screen = "home"
        val name = keyName(keyCode) ?: return super.onKeyDown(keyCode, event)
        if (keyCode == KeyEvent.KEYCODE_DPAD_CENTER || keyCode == KeyEvent.KEYCODE_ENTER) {
            // Holding OK opens app options, like ≡. Decided on release so a short press still opens the app.
            if (event.repeatCount == 0) { okDownAt = event.eventTime; okHeld = false }
            else if (!okHeld && event.eventTime - okDownAt >= 600) { okHeld = true; tv.onKey("m") }
            return true
        }
        if (keyCode == KeyEvent.KEYCODE_BACK && tv.screen == "home" && tv.pick == null && tv.sheet == null && !tv.moving) return true
        when (keyCode) {
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT -> sound { tick() }
            KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_DEL -> sound { back() }
        }
        tv.onKey(name)
        return true
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean {
        if (keyCode == KeyEvent.KEYCODE_DPAD_CENTER || keyCode == KeyEvent.KEYCODE_ENTER) {
            if (!okHeld) { sound { tap() }; tv.onKey("Enter") }
            return true
        }
        return keyName(keyCode) != null || super.onKeyUp(keyCode, event)
    }

    private fun keyName(code: Int): String? = when (code) {
        KeyEvent.KEYCODE_DPAD_UP -> "ArrowUp"
        KeyEvent.KEYCODE_DPAD_DOWN -> "ArrowDown"
        KeyEvent.KEYCODE_DPAD_LEFT -> "ArrowLeft"
        KeyEvent.KEYCODE_DPAD_RIGHT -> "ArrowRight"
        KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER -> "Enter"
        KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE -> "Escape"
        KeyEvent.KEYCODE_MENU -> "m"
        KeyEvent.KEYCODE_SETTINGS -> "q"
        KeyEvent.KEYCODE_TV_INPUT -> "input"
        KeyEvent.KEYCODE_PROG_RED -> "red"
        KeyEvent.KEYCODE_PROG_GREEN -> "green"
        KeyEvent.KEYCODE_PROG_YELLOW -> "yellow"
        KeyEvent.KEYCODE_PROG_BLUE -> "blue"
        in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9 -> (code - KeyEvent.KEYCODE_0).toString()
        // Keyboard stand-ins for testing with adb or a keyboard, as in the prototype.
        KeyEvent.KEYCODE_M -> "m"
        KeyEvent.KEYCODE_Q -> "q"
        KeyEvent.KEYCODE_G -> "g"
        else -> null
    }

    override fun onDestroy() {
        sounds.release()
        super.onDestroy()
        scope.cancel()
    }
}
