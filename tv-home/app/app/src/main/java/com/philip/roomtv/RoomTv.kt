package com.philip.roomtv

import android.media.tv.TvInputManager
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

data class Row(
    val label: String, val note: String = "", val value: String = "", val toggle: Boolean? = null,
    val slider: String? = null, val run: () -> Unit = {}
)
data class Pick(val title: String, val sub: String, val options: List<String>, val current: String, val run: (String) -> Unit)
data class HomeAct(val id: String, val name: String, val live: Boolean = false, val to: String? = null)
data class InputItem(val mono: String, val name: String, val where: String)
data class Hour(val t: String, val v: String, val moon: Boolean, val cloud: Boolean)
data class Day(val n: String, val hi: String, val lo: String)
data class Wx(
    val city: String, val cond: String, val temp: String, val hl: String, val feels: String,
    val hum: String, val wind: String, val hours: List<Hour>, val days: List<Day>
)

/** Home switches to the daily photo once, when the photos first arrive; picking an illustration later sticks. */
private fun withPhotos(store: Store): String {
    if (store.bool("photosAdded", false)) return store.str("scene", "photo")
    store.save(mapOf("photosAdded" to true, "scene" to "photo"), emptyMap(), emptyMap())
    return "photo"
}

/** A dock saved before the Movies tile existed gets it added once; removing it later sticks. */
private fun withMovies(store: Store): List<String> {
    val saved = store.list("dock", DEFAULT_DOCK)
    if (store.bool("moviesAdded", false)) return saved
    store.save(mapOf("moviesAdded" to true), emptyMap(), emptyMap())
    return if ("movies" in saved || saved.size >= DOCK_SLOTS) saved else saved + "movies"
}

/** The whole home screen's state, ported from the prototype's Component class. */
class RoomTv(val sys: TvSystem, private val store: Store, private val scope: CoroutineScope) {
    var screen by mutableStateOf("home")
    var zone by mutableStateOf("apps")
    var ai by mutableIntStateOf(0)
    /** Which way focus last moved along the dock (-1 left, 1 right), so the new card can tilt in from that side. */
    var dockDir by mutableIntStateOf(1)
    var pi by mutableIntStateOf(0)
    var gi by mutableIntStateOf(0)
    var li by mutableIntStateOf(0)
    var ci by mutableIntStateOf(0)
    var ri by mutableIntStateOf(0)
    var col by mutableStateOf("nav")
    var scene by mutableStateOf(withPhotos(store))
    var city by mutableIntStateOf(store.int("city", 0))
    var celsius by mutableStateOf(store.bool("celsius", true))
    var h24 by mutableStateOf(store.bool("h24", true))
    var showWx by mutableStateOf(store.bool("showWx", true))
    var offline by mutableStateOf(false)
    var oneHome by mutableStateOf(store.bool("oneHome", false))
    var helper by mutableStateOf(store.bool("helper", false))
    val tv = mutableStateMapOf<String, Any>().apply { putAll(store.tv(TV_DEFAULTS)) }
    var pick by mutableStateOf<Pick?>(null)
    var pi2 by mutableIntStateOf(0)
    var updating by mutableStateOf("")
    var slide by mutableIntStateOf(0)
    var veil by mutableStateOf(false)
    var ki by mutableIntStateOf(0)
    var cAsked by mutableStateOf<Int?>(null)
    var cThinking by mutableStateOf(false)
    var aStack by mutableStateOf(listOf("root"))
    var aIdx by mutableIntStateOf(0)
    val adv = mutableStateMapOf<String, Any>()
    var hubPage by mutableIntStateOf(0)
    var hubIdx by mutableIntStateOf(0)
    var cc by mutableIntStateOf(0)
    var pr by mutableIntStateOf(0)
    var notifs by mutableStateOf(FIRST_NOTIFS)
    var infoId by mutableStateOf<String?>(null)
    var infoBack by mutableStateOf<String?>(null)
    var ia by mutableIntStateOf(0)
    var dock by mutableStateOf(withMovies(store))
    var sheet by mutableStateOf<String?>(null)
    var si by mutableIntStateOf(0)
    var moving by mutableStateOf(false)
    var slot by mutableIntStateOf(0)
    var sa by mutableIntStateOf(0)
    var sv by mutableIntStateOf(0)
    var so by mutableIntStateOf(0)
    var toast by mutableStateOf("")
    var now by mutableLongStateOf(System.currentTimeMillis())
    var hdmiStates by mutableStateOf(listOf(-1, -1, -1, -1))
    /** False lets the TV sleep: after the slideshow has run its time, or when the slideshow is off. */
    var keepAwake by mutableStateOf(true)

    var lastInput = SystemClock.uptimeMillis()
    private var saverSince = 0L
    private var wasSaver = false
    private var toastJob: Job? = null
    private var claudeJob: Job? = null
    private var updateJob: Job? = null

    // ---- TV values ------------------------------------------------------------------------------------------------

    fun tb(k: String) = tv[k] as? Boolean ?: false
    fun ts(k: String) = tv[k]?.toString() ?: ""
    fun ti(k: String) = tv[k] as? Int ?: 0

    fun setTv(vararg patch: Pair<String, Any>) {
        patch.forEach { (k, v) -> tv[k] = v }
        save()
    }

    fun flipTv(k: String) = setTv(k to !tb(k))

    fun nudge(key: String, dir: Int) {
        val v = (ti(key) + dir * 5).coerceIn(0, RANGE[key] ?: 100)
        setTv(key to v)
        if (key == "volume") sys.setVolumePercent(v)
    }

    /** Reads what the TV itself knows, each time Home comes back. */
    fun refreshFromTv() {
        tv["volume"] = sys.volumePercent()
        hdmiStates = (1..4).map { sys.hdmiState(it) }
        loadApps(sys)
        gi = gi.coerceIn(0, maxOf(0, APPS.size - 1))
    }

    fun save() = store.save(
        values = mapOf("scene" to scene, "city" to city, "celsius" to celsius, "h24" to h24, "showWx" to showWx, "oneHome" to oneHome, "helper" to helper),
        lists = mapOf("dock" to dock),
        tv = tv.toMap()
    )

    // ---- Words and time ---------------------------------------------------------------------------------------------

    fun tell(text: String) {
        toastJob?.cancel()
        toast = text
        toastJob = scope.launch { delay(2600); toast = "" }
    }

    fun deg(c: Int) = (if (celsius) c else Math.round(c * 9 / 5.0 + 32).toInt()).toString() + "°"

    private val fmt24 = SimpleDateFormat("HH:mm", Locale.ENGLISH)
    private val fmt12 = SimpleDateFormat("h:mm a", Locale.ENGLISH)
    private val fmtDate = SimpleDateFormat("EEEE, d MMMM", Locale.ENGLISH)

    fun clockText(): String = (if (h24) fmt24 else fmt12).format(now)

    fun dateText(): String = fmtDate.format(now)

    // Built once per minute and setting, not on every frame: each screen asks for it several times.
    private var wxKey = ""
    private var wxCache: Wx? = null

    fun weather(): Wx {
        val key = "$city|$celsius|$h24|${now / 60_000}|${live?.at}"
        wxCache?.let { if (key == wxKey) return it }
        return buildWeather().also { wxCache = it; wxKey = key }
    }

    /** The latest Open-Meteo reading. Null until the first one arrives (or with no internet): then the sample shows. */
    var live by mutableStateOf<LiveWx?>(null)
    private var lastTry = 0L

    /** Checks once a minute; asks Open-Meteo every 30 minutes, at once when the city changes, and retries after 5 minutes. */
    private val weatherJob = scope.launch {
        while (true) {
            val l = live
            val t = System.currentTimeMillis()
            val due = l == null || l.city != city || t - l.at > 30 * 60_000
            if (due && (t - lastTry > 5 * 60_000 || (l != null && l.city != city))) {
                lastTry = t
                val want = city
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { fetchWeather(want) }?.let { live = it }
            }
            delay(60_000)
        }
    }

    private fun liveWeather(l: LiveWx): Wx {
        val c = CITIES[city]
        val r = { v: Double -> deg(Math.round(v).toInt()) }
        val nowHour = SimpleDateFormat("yyyy-MM-dd'T'HH:00", Locale.ENGLISH).format(now)
        val start = l.hourTimes.indexOf(nowHour).let { if (it < 0) 0 else it + 1 }
        val inFmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm", Locale.ENGLISH)
        val hourFmt = SimpleDateFormat(if (h24) "HH:mm" else "h a", Locale.ENGLISH)
        val hours = (start until minOf(start + 8, l.hourTimes.size)).map { i ->
            val label = runCatching { hourFmt.format(inFmt.parse(l.hourTimes[i])!!) }.getOrDefault(l.hourTimes[i].takeLast(5))
            Hour(label, r(l.hourTemps[i]), moon = !l.hourDay[i] && !cloudy(l.hourCodes[i]), cloud = cloudy(l.hourCodes[i]))
        }
        val dFmt = SimpleDateFormat("yyyy-MM-dd", Locale.ENGLISH)
        val dayFmt = SimpleDateFormat("EEE", Locale.ENGLISH)
        val days = (1 until minOf(7, l.dayDates.size)).map { i ->
            Day(runCatching { dayFmt.format(dFmt.parse(l.dayDates[i])!!) }.getOrDefault(l.dayDates[i]), r(l.dayHi[i]), r(l.dayLo[i]))
        }
        val hi = l.dayHi.firstOrNull() ?: l.temp
        val lo = l.dayLo.firstOrNull() ?: l.temp
        return Wx(c.city, condition(l.code, l.day), r(l.temp), "H ${r(hi)} L ${r(lo)}", r(l.feels), "${l.hum}%", "${Math.round(l.wind)} km/h", hours, days)
    }

    private fun buildWeather(): Wx {
        live?.let { if (it.city == city && System.currentTimeMillis() - it.at < 3 * 3600_000) return liveWeather(it) }
        val c = CITIES[city]
        val cal = Calendar.getInstance().apply { timeInMillis = now; add(Calendar.HOUR_OF_DAY, 1); set(Calendar.MINUTE, 0) }
        val hourFmt = SimpleDateFormat(if (h24) "HH:mm" else "h a", Locale.ENGLISH)
        val hours = (0 until 8).map { i ->
            val t = hourFmt.format(cal.timeInMillis).also { cal.add(Calendar.HOUR_OF_DAY, 1) }
            Hour(t, deg(c.t - minOf(i, 3)), moon = c.cond != "Cloudy" && i != 5, cloud = c.cond == "Cloudy" || i == 5)
        }
        val dayCal = Calendar.getInstance().apply { timeInMillis = now }
        val dayFmt = SimpleDateFormat("EEE", Locale.ENGLISH)
        val hiAdd = listOf(0, 1, -1, -2, 0, 1)
        val loAdd = listOf(0, 0, -1, -1, 0, 1)
        val days = (0 until 6).map { i ->
            dayCal.add(Calendar.DAY_OF_YEAR, 1)
            Day(dayFmt.format(dayCal.timeInMillis), deg(c.hi + hiAdd[i]), deg(c.lo + loAdd[i]))
        }
        return Wx(c.city, c.cond, deg(c.t), "H ${deg(c.hi)} L ${deg(c.lo)}", deg(c.t - 1), c.hum, c.wind, hours, days)
    }

    // ---- Home -------------------------------------------------------------------------------------------------------

    fun homeActs(): List<HomeAct> = buildList {
        add(HomeAct("ps", "PlayStation", live = true))
        add(HomeAct("send", "Send to TV", to = "send"))
        add(HomeAct("inputs", "Inputs", to = "inputs"))
        add(HomeAct("sound", "Sound", to = "soundc"))
        add(HomeAct("quick", "Control center", to = "quick"))
        add(HomeAct("settings", "Settings", to = "settings"))
        if (tb("claudeHome")) add(HomeAct("claude", "Ask Claude", to = "claude"))
        if (oneHome) add(HomeAct("sentence", "One Sentence", to = "sentence"))
    }

    fun dockItems() = dock + "all"

    fun pressDock(id: String) {
        if (id == "all") { screen = "apps"; gi = 0; return }
        if (id == "chrome" || id == "tcl") { openBrowser(); return }
        if (id == "gtv") { tell("Opening Google TV"); sys.openGoogleHome(); return }
        if (id == "movies" && !sys.isInstalled(MOVIES_PKG)) { openMovieSetup(); return }
        launchApp(id)
    }

    /** Shown instead of doing nothing when the movie app isn't installed yet. */
    private fun openMovieSetup() {
        val options = listOf("Open $MOVIES_NAME in the Play Store", "Not now")
        pick = Pick("Set up your movie library", "Your movies play through $MOVIES_NAME. Install it, then add your server in the app.", options, "") { v ->
            if (v == options[0]) { if (sys.openStore(MOVIES_PKG)) tell("Opening the Play Store") else tell("Couldn’t open the Play Store") }
        }
        pi2 = 0
    }

    private fun launchApp(id: String) {
        val a = APP_BY_ID[id] ?: return
        if (sys.launch(a.pkg)) tell("Opening ${a.name}") else tell("${a.name} isn’t installed")
    }

    fun pressAct(p: HomeAct) {
        if (p.to != null) {
            openScreen(p.to)
            ci = 0; ri = 0; col = "nav"; li = 0; slot = 0
        } else switchHdmi(1)
    }

    fun switchHdmi(port: Int) {
        if (sys.switchToHdmi(port)) tell("Switching to HDMI $port") else tell("Couldn’t switch to HDMI $port")
    }

    // Chrome has no TV build and needs a pointer, so the web entry always offers ways that don't rely on it.
    fun openBrowser() {
        val options = listOf("Send a tab from my Mac or phone", "Open Chrome (needs a pointer)", "Open TCL Browser", "Cancel")
        pick = Pick("Open the web", "Casting a tab is the easiest way", options, "") { v ->
            when (v) {
                options[0] -> openScreen("send")
                options[1] -> launchApp("chrome")
                options[2] -> launchApp("tcl")
            }
        }
        pi2 = 0
    }

    fun openScreen(s: String) {
        screen = s; pr = 0; pick = null
        if (s == "inputs") hdmiStates = (1..4).map { sys.hdmiState(it) }
    }

    fun openInfo(id: String, back: String? = null) {
        screen = "info"; infoId = id; infoBack = back ?: "settings"; ia = 0; sheet = null
    }

    fun toSettings(id: String) {
        screen = "settings"; ci = catIndex(id); col = "rows"; ri = 0
    }

    fun inputs(): List<InputItem> {
        fun where(port: Int, fallback: String) = when (hdmiStates[port - 1]) {
            TvInputManager.INPUT_STATE_CONNECTED -> "On · HDMI $port"
            TvInputManager.INPUT_STATE_CONNECTED_STANDBY -> "Standby · HDMI $port"
            TvInputManager.INPUT_STATE_DISCONNECTED -> "Nothing connected"
            else -> fallback
        }
        return listOf(
            InputItem("TV", "Live TV", "Antenna"),
            InputItem("1", "PlayStation 5", where(1, "On · HDMI 1")),
            InputItem("2", "HDMI 2", where(2, "Nothing connected")),
            InputItem("3", "HDMI 3", where(3, "Nothing connected")),
            InputItem("4", "HDMI 4", where(4, "Nothing connected")),
            InputItem("USB", "USB", "No stick connected")
        )
    }

    fun pressInput(i: Int) {
        when (i) {
            0 -> { tell("Opening Live TV from the antenna"); if (!sys.openLiveTv()) tell("Couldn’t open Live TV") }
            in 1..4 -> if (hdmiStates[i - 1] == TvInputManager.INPUT_STATE_DISCONNECTED) tell("Nothing is connected to HDMI $i") else switchHdmi(i)
            else -> if (!sys.openUsb()) tell("No USB stick found")
        }
    }

    // ---- Settings ---------------------------------------------------------------------------------------------------

    // Returns to the card this section was opened from.
    fun toHub() {
        val id = CATS[ci].id
        val main = HUB_MAIN.indexOf(id)
        col = "nav"
        if (main >= 0) { hubPage = 0; hubIdx = main } else { hubPage = 1; hubIdx = maxOf(0, HUB_MORE.indexOf(id)) }
    }

    fun openHubCard(page: Int, i: Int) {
        val id = (if (page == 0) HUB_MAIN else HUB_MORE)[i]
        if (id == "more") { hubPage = 1; hubIdx = 0; return }
        ci = catIndex(id); col = "rows"; ri = 0; hubPage = page; hubIdx = i
    }

    fun hubSummary(id: String): String = when (id) {
        "picture" -> ts("mode") + " mode"
        "sound" -> ts("soundMode") + " · " + ts("output")
        "network" -> if (tb("wifi")) ts("network") + " · Connected" else "Wi-Fi off"
        "devices" -> "PlayStation 5 on HDMI 1"
        "remote" -> "Keys and pairing"
        "home" -> SCENE_NAMES[scene] + " background"
        "slideshow" -> "Starts after " + ts("saver")
        "sleep" -> if (ts("timer") == "Off") "No sleep timer" else "Sleep timer: " + ts("timer")
        "more" -> "Apps, language, privacy, Android and more"
        "weather" -> CITIES[city].city
        "features" -> "One Sentence, Claude, monkey"
        "apps" -> "Permissions and updates"
        "storage" -> "Space and USB"
        "language" -> ts("language")
        "access" -> "Captions and text"
        "parental" -> if (tb("pinOn")) "PIN on" else "PIN off"
        "privacy" -> "Mic, location, data"
        "accounts" -> "Google account"
        "system" -> "Updates and reset"
        "android" -> "The whole Android menu"
        "developer" -> "Debugging tools"
        "links" -> "The TV’s own pages"
        else -> ""
    }

    fun androidPress(row: ARow) {
        when {
            row.to != null -> { aStack = aStack + row.to; aIdx = 0 }
            row.info != null -> openInfo(row.info, "android")
            row.go != null -> openScreen(row.go)
            row.on != null -> adv[row.on] = !(adv[row.on] as? Boolean ?: row.d)
            row.opts != null -> { val key = "o:" + row.l; adv[key] = ((adv[key] as? Int ?: 0) + 1) % row.opts.size }
            row.v != null -> openPage("Opening Android settings", android.provider.Settings.ACTION_SETTINGS)
        }
    }

    fun choose(title: String, key: String, options: List<String>, sub: String = "Choose one") {
        val cur = ts(key)
        pick = Pick(title, sub, options, cur) { v -> setTv(key to v) }
        pi2 = maxOf(0, options.indexOf(cur))
    }

    fun openWifi() {
        pick = Pick("Wi-Fi network", "Connected to " + ts("network"), NETWORKS, ts("network")) { v -> setTv("network" to v); tell("Connected to $v") }
        pi2 = maxOf(0, NETWORKS.indexOf(ts("network")))
    }

    fun openReset() {
        pick = Pick("Reset the TV?", "This erases your apps, accounts and settings. It can’t be undone.", listOf("Cancel", "Erase everything"), "") { v ->
            if (v != "Cancel") openPage("Reset is in the TV’s own settings", android.provider.Settings.ACTION_SETTINGS)
        }
        pi2 = 0
    }

    fun confirmRestart() {
        pick = Pick("Restart the TV?", "Your apps and settings stay as they are.", listOf("Cancel", "Restart"), "") { v ->
            if (v != "Cancel") tell("Restart from the TV’s power menu: hold the power button")
        }
        pi2 = 0
    }

    fun checkUpdate() {
        updateJob?.cancel()
        updating = "Checking…"
        updateJob = scope.launch { delay(1400); updating = "Up to date" }
    }

    /** Opens one of the TV's own pages and says so. */
    fun openPage(say: String, action: String) {
        tell(say)
        sys.openSettings(action)
    }

    fun openAppDetails(pkg: String) {
        tell("Opening the app’s page")
        sys.openAppDetails(pkg)
    }

    // ---- Extras -----------------------------------------------------------------------------------------------------

    fun askClaude(i: Int) {
        val item = CLAUDE_ASKS[i]
        claudeJob?.cancel()
        ki = i; cAsked = i; cThinking = true
        claudeJob = scope.launch {
            delay(if (item.voice) 1400 else 800)
            cThinking = false
            if (item.did == "timer") setTv("timer" to "At midnight")
            if (item.did == "ps") switchHdmi(1)
        }
    }

    fun sentenceGo() = tell(S_APPS[sa] + ", " + S_VOL[sv] + " volume, off " + S_OFF[so])

    // The slideshow only starts from Home. An open app, game or input never reaches this screen.
    fun checkIdle() {
        val t = SystemClock.uptimeMillis()
        val after = SAVER_AFTER_MS[ts("saver")]
        keepAwake = after != null && !(screen == "saver" && t - saverSince > (SAVER_SLEEP_MS[ts("saverSleep")] ?: Long.MAX_VALUE))
        if (screen == "saver" && !wasSaver) saverSince = t
        wasSaver = screen == "saver"
        if (after != null && screen == "home" && sheet == null && pick == null && !moving && t - lastInput > after) {
            screen = "saver"
            saverSince = t
        }
    }

    fun nextSlide() {
        if (screen == "saver") { veil = !veil; slide += 1 }
    }

    fun slideEveryMs() = EVERY_MS[ts("saverEvery")] ?: 30_000L
}
