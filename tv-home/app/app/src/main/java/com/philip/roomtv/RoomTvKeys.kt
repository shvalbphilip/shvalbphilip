package com.philip.roomtv

import android.os.SystemClock

/**
 * Every press, as the prototype handles it. Keys arrive already named: ArrowUp/Down/Left/Right, Enter, Escape,
 * m (≡ or holding OK), 1–9, q (Control center), g (Game bar), and the remote's red, green, yellow, blue, input.
 */
fun RoomTv.onKey(k: String) {
    lastInput = SystemClock.uptimeMillis()
    keepAwake = true
    val back = k == "Escape" || k == "Backspace"

    if (screen == "saver") { screen = "home"; return }

    pick?.let { p ->
        val n = p.options.size
        when {
            k == "ArrowUp" -> pi2 = maxOf(0, pi2 - 1)
            k == "ArrowDown" -> pi2 = minOf(n - 1, pi2 + 1)
            k == "Enter" -> { val v = p.options[pi2]; pick = null; p.run(v) }
            back -> pick = null
        }
        return
    }

    if (sheet != null) {
        val rows = sheetRows()
        when {
            k == "ArrowUp" -> si = maxOf(0, si - 1)
            k == "ArrowDown" -> si = minOf(rows.size - 1, si + 1)
            k == "Enter" -> { rows[minOf(si, rows.size - 1)].run(); si = 0 }
            back -> { sheet = null; si = 0 }
        }
        return
    }

    if (moving) {
        fun swap(j: Int) {
            if (j in dock.indices) {
                val d = dock.toMutableList()
                d[ai] = d[j].also { d[j] = d[ai] }
                dock = d; ai = j; save()
            }
        }
        when {
            k == "ArrowLeft" -> swap(ai - 1)
            k == "ArrowRight" -> swap(ai + 1)
            k == "Enter" || back -> { moving = false; tell("Moved") }
        }
        return
    }

    // The remote's own keys, from anywhere in Room TV. Each one depends on the TV letting the app see it.
    when (k) {
        "red" -> { switchHdmi(1); return }
        "green" -> { openScreen("send"); return }
        "yellow" -> { pressDock("store"); return }
        "input" -> { openScreen("inputs"); li = 0; return }
        "blue" -> {
            when (ts("blue")) {
                "Spotify" -> pressDock("spotify")
                "Settings" -> { screen = "settings"; col = "nav"; hubPage = 0; hubIdx = 0 }
                "Inputs" -> { openScreen("inputs"); li = 0 }
                else -> tell("Choose what the blue key opens in Settings, Remote")
            }
            return
        }
    }

    if (screen == "home") {
        val items = dockItems()
        val acts = homeActs()
        // The shortcut icons sit at the top, beside the weather: Up from the dock reaches them, Left from the first one reaches the weather.
        if (k == "ArrowUp" && zone == "apps") zone = "acts"
        if (k == "ArrowDown" && (zone == "acts" || zone == "wx")) zone = "apps"
        if (zone == "apps") {
            if (k == "ArrowLeft") { dockDir = -1; ai = maxOf(0, ai - 1) }
            if (k == "ArrowRight") { dockDir = 1; ai = minOf(items.size - 1, ai + 1) }
            if (k == "Enter") pressDock(items[ai])
            if (k == "m" && items[ai] != "all") { sheet = items[ai]; si = 0 }
        }
        if (k.length == 1 && k[0] in '1'..'9' && tb("numKeys")) {
            val i = k.toInt() - 1
            if (i < dock.size) { zone = "apps"; ai = i; pressDock(dock[i]) }
        }
        if (k == "q") openScreen("quick")
        if (k == "g") openScreen("game")
        if (zone == "acts") {
            if (k == "ArrowLeft") { if (pi == 0 && showWx && !offline) zone = "wx" else pi = maxOf(0, pi - 1) }
            if (k == "ArrowRight") pi = minOf(acts.size - 1, pi + 1)
            if (k == "Enter") pressAct(acts[minOf(pi, acts.size - 1)])
        }
        if (zone == "wx") {
            if (k == "ArrowRight") { zone = "acts"; pi = 0 }
            if (k == "Enter") screen = "weather"
        }
        return
    }

    if (screen == "quick") {
        val it = controlItems()[cc]
        if (it.slider != null && k == "ArrowUp") nudge(it.slider, 1)
        else if (it.slider != null && k == "ArrowDown") nudge(it.slider, -1)
        else if (k == "ArrowUp") controlMove(0, -1)
        else if (k == "ArrowDown") controlMove(0, 1)
        if (k == "ArrowLeft") controlMove(-1, 0)
        if (k == "ArrowRight") controlMove(1, 0)
        if (k == "Enter" && it.slider == null) it.run()
        if (back) screen = "home"
        return
    }

    if (screen == "android") {
        val rows = ANDROID.getValue(aStack.last()).rows
        when {
            k == "ArrowUp" -> aIdx = maxOf(0, aIdx - 1)
            k == "ArrowDown" -> aIdx = minOf(rows.size - 1, aIdx + 1)
            k == "Enter" -> androidPress(rows[aIdx])
            back -> if (aStack.size > 1) { aStack = aStack.dropLast(1); aIdx = 0 } else toSettings("android")
        }
        return
    }

    if (screen == "info") {
        val acts = infoFor(infoId ?: "device").acts
        when {
            k == "ArrowLeft" -> ia = maxOf(0, ia - 1)
            k == "ArrowRight" -> ia = minOf(acts.size - 1, ia + 1)
            k == "Enter" -> pressInfoAct(ia)
            back -> screen = infoBack ?: "settings"
        }
        return
    }

    if (screen in listOf("soundc", "send", "notifs", "game")) {
        val rows = panelRows(screen)
        val row = rows.getOrNull(minOf(pr, maxOf(0, rows.size - 1)))
        if (k == "ArrowUp") pr = maxOf(0, pr - 1)
        if (k == "ArrowDown") pr = minOf(maxOf(0, rows.size - 1), pr + 1)
        if (row?.slider != null && k == "ArrowLeft") nudge(row.slider, -1)
        if (row?.slider != null && k == "ArrowRight") nudge(row.slider, 1)
        if (row != null && k == "Enter" && row.slider == null) row.run()
        if (back) screen = "home"
        return
    }

    if (back && screen != "settings" && screen != "sentence") { screen = "home"; return }

    if (screen == "claude") {
        if (k == "ArrowUp") ki = maxOf(0, ki - 1)
        if (k == "ArrowDown") ki = minOf(CLAUDE_ASKS.size - 1, ki + 1)
        if (k == "Enter") askClaude(ki)
        return
    }

    if (screen == "weather") {
        if (k == "Enter") {
            if (offline) { offline = false; return }
            toSettings("weather")
        }
        return
    }

    if (screen == "apps" || screen == "inputs") {
        val isApps = screen == "apps"
        val cols = if (isApps) 5 else 3
        val n = if (isApps) APPS.size else 6
        val i = if (isApps) gi else li
        val step = when (k) { "ArrowLeft" -> -1; "ArrowRight" -> 1; "ArrowUp" -> -cols; "ArrowDown" -> cols; else -> 0 }
        if (step != 0 && i + step in 0 until n) { if (isApps) gi = i + step else li = i + step }
        if (k == "Enter") { if (isApps) pressDock(APPS[i].id) else pressInput(i) }
        if (isApps && k == "m") { sheet = APPS[i].id; si = 0 }
        return
    }

    if (screen == "settings") {
        val rows = rowsFor(CATS[ci].id)
        if (col == "nav") {
            val cols = if (hubPage == 0) 3 else 4
            val n = (if (hubPage == 0) HUB_MAIN else HUB_MORE).size
            val step = when (k) { "ArrowLeft" -> -1; "ArrowRight" -> 1; "ArrowUp" -> -cols; "ArrowDown" -> cols; else -> 0 }
            if (step != 0 && hubIdx + step in 0 until n) hubIdx += step
            if (k == "Enter") openHubCard(hubPage, hubIdx)
            if (back) { if (hubPage == 1) { hubPage = 0; hubIdx = 8 } else screen = "home" }
        } else {
            if (k == "ArrowUp") ri = maxOf(0, ri - 1)
            if (k == "ArrowDown") ri = minOf(rows.size - 1, ri + 1)
            val row = rows[minOf(ri, rows.size - 1)]
            if (k == "Enter" && row.slider == null) row.run()
            if (row.slider != null && k == "ArrowLeft") nudge(row.slider, -1)
            else if (row.slider != null && k == "ArrowRight") nudge(row.slider, 1)
            else if (k == "ArrowLeft") toHub()
            if (back) toHub()
        }
        return
    }

    if (screen == "sentence") {
        if (back) { toSettings("features"); return }
        when (k) {
            "ArrowLeft" -> slot = maxOf(0, slot - 1)
            "ArrowRight" -> slot = minOf(2, slot + 1)
            "ArrowUp" -> when (slot) { 0 -> sa = (sa + S_APPS.size - 1) % S_APPS.size; 1 -> sv = (sv + S_VOL.size - 1) % S_VOL.size; else -> so = (so + S_OFF.size - 1) % S_OFF.size }
            "ArrowDown" -> when (slot) { 0 -> sa = (sa + 1) % S_APPS.size; 1 -> sv = (sv + 1) % S_VOL.size; else -> so = (so + 1) % S_OFF.size }
            "Enter" -> sentenceGo()
        }
    }
}
