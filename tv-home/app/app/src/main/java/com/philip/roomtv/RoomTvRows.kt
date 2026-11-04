package com.philip.roomtv

import android.provider.Settings

data class CcItem(
    val id: String, val label: String, val sub: String, val icon: String, val c: Int, val r: Int,
    val cs: Int = 1, val rs: Int = 1, val on: Boolean = false, val slider: String? = null, val wide: Boolean = false,
    val run: () -> Unit
)
data class InfoGroup(val title: String, val items: List<Pair<String, String>>)
data class InfoPage(val title: String, val sub: String, val groups: List<InfoGroup>, val acts: List<String>)

// Settings that really change something today. Every other switch, choice and slider is saved in Room TV only,
// so its row says so instead of pretending to work.
private val REAL = setOf(
    "volume", "brightness", "saver", "saverBuddy", "saverEvery", "saverInfo", "saverSleep",
    "shelfOn", "claudeHome", "numKeys", "blue", "hdmi1", "uiSounds"
)
const val NOT_CONNECTED = "Not connected yet"
const val NOT_CONNECTED_SAY = "That isn’t connected to the TV yet"

private fun inertNote(key: String, note: String) = when {
    key in REAL -> note
    note.isEmpty() || note.startsWith("Opens the TV") -> NOT_CONNECTED
    else -> "$note · $NOT_CONNECTED"
}

private fun RoomTv.flip(label: String, key: String, note: String = "") = Row(label, inertNote(key, note), toggle = tb(key), run = { flipTv(key) })
private fun RoomTv.list(label: String, key: String, options: List<String>, note: String = "") =
    Row(label, inertNote(key, note), value = ts(key), run = { choose(label, key, options) })
private fun RoomTv.slide(label: String, key: String, note: String = "") =
    Row(label, inertNote(key, note), value = ti(key).toString(), slider = key, run = { nudge(key, if (ti(key) >= (RANGE[key] ?: 100)) -20 else 1) })
private fun RoomTv.go(label: String, value: String, say: String, note: String = "") =
    if (say.startsWith("Simulated")) Row(label, if (note.isEmpty()) NOT_CONNECTED else "$note · $NOT_CONNECTED", value, run = { tell(NOT_CONNECTED_SAY) })
    else Row(label, note, value, run = { tell(say) })
private fun RoomTv.page(label: String, value: String, say: String, action: String, note: String = "") =
    Row(label, note, value, run = { openPage(say, action) })
private fun info(label: String, value: String, note: String = "") = Row(label, note, value)

fun RoomTv.panelRows(id: String): List<Row> = when (id) {
    "soundc" -> listOf(
        slide("Volume", "volume"),
        list("Sound mode", "soundMode", listOf("User", "Standard", "Night", "Sports", "Movie", "Music", "News"), "Opens the TV’s own page"),
        list("Sound output", "output", listOf("TV speakers", "Bluetooth", "Headphones", "Optical", "HDMI ARC"), "Lists what Android can see"),
        flip("Auto volume", "autoVol", "Keeps loud adverts and quiet scenes even"),
        flip("Night mode", "night", "Softer peaks, clearer voices"),
        flip("Adaptive sound", "adaptive", "Picks a mode for what’s playing"),
        list("Dolby and surround", "surround", listOf("Dolby Atmos", "Simulated surround", "Off"), "Opens the TV’s own page"),
        slide("Lip-sync delay", "lipsync", "Opens the TV’s own page"),
        go("Audio only", "Screen off", "Simulated: the screen goes dark and the sound keeps playing"),
        page("All sound settings", "Open", "Opens the TV’s sound settings", Settings.ACTION_SOUND_SETTINGS)
    )
    "send" -> listOf(
        go("Chromecast", "Ready", "Cast from a phone app, or from Chrome on your Mac", "From phone apps and Chrome on the Mac"),
        Row("AirPlay", "Mac and iPhone. The free app stops after about 15 minutes", "Open receiver", run = {
            if (sys.launch(AIRPLAY_PKG)) tell("Opening the AirPlay receiver app") else tell("The AirPlay receiver isn’t installed")
        }),
        go("Screen mirroring", "Ready", "Pick this TV on your Android phone or Windows PC", "Android phones and Windows"),
        go("Spotify Connect", "Ready", "Pick this TV in Spotify’s device list", "Choose this TV inside Spotify"),
        go("YouTube and Netflix", "Ready", "Tap Cast in the app on your phone", "Tap Cast inside the app")
    )
    "notifs" -> if (notifs.isEmpty()) emptyList() else
        notifs.map { n -> Row(n.label, n.note, "Dismiss", run = { notifs = notifs.filter { it.id != n.id }; pr = 0 }) } +
            Row("Clear all", run = { notifs = emptyList(); pr = 0 })
    "game" -> listOf(
        info("Input", "HDMI 1"),
        info("PlayStation 5", "On"),
        Row("Picture", value = "Open", run = { toSettings("picture") }),
        Row("Sound", value = "Open", run = { openScreen("soundc") }),
        flip("Crosshair", "crosshair", "Drawing over HDMI needs testing on the TV"),
        go("Shadow boost", "Open", "Opens the TV’s game settings")
    )
    else -> emptyList()
}

fun RoomTv.controlItems(): List<CcItem> {
    val timers = listOf("Off", "30 minutes", "1 hour", "2 hours")
    return listOf(
        CcItem("wifi", "Wi-Fi", if (tb("wifi")) ts("network") else "Off", "wifi", 1, 1, on = tb("wifi"), run = { flipTv("wifi") }),
        CcItem("bt", "Bluetooth", if (tb("bluetooth")) "On" else "Off", "bt", 2, 1, on = tb("bluetooth"), run = { flipTv("bluetooth") }),
        CcItem("send", "Send to TV", "Ready", "send", 1, 2, run = { openScreen("send") }),
        CcItem("audio", "Audio only", "Not connected", "audio", 2, 2, run = { tell(NOT_CONNECTED_SAY) }),
        CcItem("now", "Nothing playing", "Now playing needs a one-time permission", "audio", 3, 1, cs = 2, rs = 2, wide = true,
            run = { tell("Now playing appears after the one-time permission") }),
        CcItem("bright", "Brightness", "", "bright", 5, 1, rs = 3, slider = "brightness", run = {}),
        CcItem("vol", "Volume", "", "sound", 6, 1, rs = 3, slider = "volume", run = {}),
        CcItem("input", "Inputs", "HDMI 1", "input", 1, 3, run = { openScreen("inputs") }),
        CcItem("sound", "Sound", ts("soundMode"), "sound", 2, 3, run = { openScreen("soundc") }),
        CcItem("picture", "Picture", ts("mode"), "picture", 3, 3, run = { toSettings("picture") }),
        CcItem("timer", "Sleep timer", ts("timer"), "timer", 4, 3, on = ts("timer") != "Off",
            run = { setTv("timer" to timers[(timers.indexOf(ts("timer")) + 1) % timers.size]) }),
        CcItem("night", "Night mode", if (tb("night")) "On" else "Off", "moon", 1, 4, on = tb("night"), run = { flipTv("night") }),
        CcItem("game", "Game bar", "PlayStation 5", "game", 2, 4, run = { openScreen("game") }),
        CcItem("bell", "Notifications", if (notifs.isNotEmpty()) "${notifs.size} new" else "None", "bell", 3, 4, run = { openScreen("notifs") }),
        CcItem("saver", "Slideshow", "Start now", "image", 4, 4, run = { screen = "saver" }),
        CcItem("settings", "Settings", "Everything else", "gear", 5, 4, cs = 2, wide = true,
            run = { screen = "settings"; col = "nav"; hubPage = 0; hubIdx = 0 })
    )
}

// Moves to the nearest tile in the pressed direction, so tiles of different sizes still feel natural.
fun RoomTv.controlMove(dx: Int, dy: Int) {
    val items = controlItems()
    fun cx(t: CcItem) = t.c + (t.cs - 1) / 2f
    fun cy(t: CcItem) = t.r + (t.rs - 1) / 2f
    val from = items[cc]
    var best = -1
    var bestScore = Float.MAX_VALUE
    items.forEachIndexed { i, t ->
        if (i == cc) return@forEachIndexed
        val along = (cx(t) - cx(from)) * dx + (cy(t) - cy(from)) * dy
        if (along <= 0) return@forEachIndexed
        val across = Math.abs((cx(t) - cx(from)) * dy) + Math.abs((cy(t) - cy(from)) * dx)
        val score = along + across * 2
        if (score < bestScore) { bestScore = score; best = i }
    }
    if (best >= 0) cc = best
}

fun RoomTv.rowsFor(id: String): List<Row> = when (id) {
    "home" -> listOf(
        Row("Background", value = SCENE_NAMES.getValue(scene), run = { scene = SCENES[(SCENES.indexOf(scene) + 1) % SCENES.size]; save() }),
        Row("Clock", value = if (h24) "24-hour" else "12-hour", run = { h24 = !h24; save() }),
        Row("Show weather on Home", toggle = showWx, run = { showWx = !showWx; save() }),
        Row("Show Top Shelf", "The focused app’s name above the dock", toggle = tb("shelfOn"), run = { flipTv("shelfOn") }),
        Row("Arrange apps", "On Home, highlight an app and press ≡", "Go to Home", run = { screen = "home"; zone = "apps"; ai = 0 })
    )
    "weather" -> listOf(
        Row("City", value = CITIES[city].city, run = { city = (city + 1) % CITIES.size; save() }),
        Row("Units", value = if (celsius) "Celsius" else "Fahrenheit", run = { celsius = !celsius; save() }),
        Row("See the forecast", value = "Open", run = { screen = "weather" })
    )
    "features" -> listOf(
        Row("One Sentence", "Set the app, volume and off time in one go", "Open", run = { screen = "sentence"; slot = 0 }),
        Row("Add One Sentence to Home", toggle = oneHome, run = { oneHome = !oneHome; pi = 0; save() }),
        Row("Ask Claude", "Ask anything, or tell the TV what to do", "Open", run = { screen = "claude"; ki = 0; cAsked = null }),
        flip("Show Ask Claude on Home", "claudeHome"),
        flip("Mic button talks to Claude", "claudeMic", "Off keeps Google voice search on the Mic"),
        Row("Monkey helper", "A small companion on Home. Off by default", toggle = helper, run = { helper = !helper; save() })
    )
    "android" -> listOf(
        Row("Open all Android settings", "Network, apps, device, security, developer, about", "Open", run = { screen = "android"; aStack = listOf("root"); aIdx = 0 }),
        Row("Network and internet", value = "Open", run = { screen = "android"; aStack = listOf("root", "network"); aIdx = 0 }),
        Row("Apps and special access", value = "Open", run = { screen = "android"; aStack = listOf("root", "apps"); aIdx = 0 }),
        Row("Device preferences", value = "Open", run = { screen = "android"; aStack = listOf("root", "device"); aIdx = 0 }),
        Row("Developer options", value = "Open", run = { screen = "android"; aStack = listOf("root", "developer"); aIdx = 0 }),
        Row("About", value = "Open", run = { screen = "android"; aStack = listOf("root", "about"); aIdx = 0 })
    )
    "slideshow" -> listOf(
        list("Start after", "saver", listOf("5 minutes", "10 minutes", "30 minutes", "Never")),
        list("Photos", "saverSource", listOf("Nature photos", "Art", "My photos", "All of them")),
        flip("Companion asleep on screen", "saverBuddy"),
        list("Change photo every", "saverEvery", EVERY_MS.keys.toList()),
        flip("Show clock and weather", "saverInfo"),
        list("Turn the TV off after", "saverSleep", listOf("1 hour", "2 hours", "4 hours", "Never"), "If the slideshow is still running"),
        Row("See the slideshow", value = "Preview", run = { screen = "saver" })
    )
    "picture" -> listOf(
        list("Picture mode", "mode", listOf("Standard", "Movie", "Vivid", "Sport", "Game")),
        slide("Backlight", "backlight"), slide("Brightness", "brightness"), slide("Contrast", "contrast"),
        slide("Colour", "colour"), slide("Sharpness", "sharp"),
        list("Colour temperature", "temp", listOf("Warm", "Normal", "Cool")),
        flip("Motion smoothing", "motion", "Off keeps films looking like films"),
        list("HDR", "hdr", listOf("Auto", "Off")),
        flip("Automatic brightness", "autoBright", "Opens the TV’s own page"),
        flip("Game mode", "gameMode", "Opens the TV’s own page"),
        Row("Reset picture", value = "Reset", run = {
            val d = TV_DEFAULTS
            setTv(*listOf("mode", "backlight", "brightness", "contrast", "colour", "sharp", "temp", "motion", "hdr").map { it to d.getValue(it) }.toTypedArray())
            tell("Picture is back to its defaults")
        })
    )
    "sound" -> listOf(
        Row("Open the sound centre", "Modes, equaliser, night mode and lip-sync", "Open", run = { openScreen("soundc") }),
        slide("Volume", "volume"),
        list("Sound mode", "soundMode", listOf("User", "Standard", "Night", "Sports", "Movie", "Music", "News")),
        slide("Balance", "balance"),
        flip("Clearer dialogue", "dialogue"),
        list("Sound output", "output", listOf("TV speakers", "Bluetooth", "Headphones", "Optical", "HDMI ARC")),
        list("Digital audio", "digital", listOf("Auto", "PCM", "Dolby")),
        flip("Interface sounds", "uiSounds", "A soft tick as you move, a tap on OK")
    )
    "display" -> listOf(
        list("Resolution", "res", listOf("Auto", "4K", "1080p", "720p"), "Auto uses the best the TV supports"),
        list("Screen fit", "fit", listOf("Auto", "16:9", "Zoom", "4:3")),
        flip("Game mode", "gameMode", "Lowers input lag when a console is on"),
        list("HDMI signal", "hdmiFormat", listOf("Standard", "Enhanced"), "Enhanced is for 4K consoles")
    )
    "network" -> listOf(
        flip("Wi-Fi", "wifi"),
        Row("Network", value = if (tb("wifi")) ts("network") else "Off", run = { if (tb("wifi")) openWifi() else tell("Turn on Wi-Fi first") }),
        info("Connection", if (tb("wifi")) "Connected · Strong signal" else "Not connected"),
        info("Ethernet", "No cable"),
        info("IP address", if (tb("wifi")) "192.168.1.24" else "None"),
        info("Wi-Fi MAC address", "AA:BB:CC:DD:EE:01"),
        Row("Full network details", "IP, gateway, DNS, signal, every MAC", "Open", run = { openInfo("netinfo") }),
        flip("Wake the TV over the network", "wake", "Lets your phone or Mac turn it on")
    )
    "devices" -> listOf(
        list("HDMI 1 is called", "hdmi1", listOf("PlayStation", "Game console", "HDMI 1")),
        info("HDMI 2", "Nothing connected"), info("HDMI 3", "Nothing connected"), info("HDMI 4", "Nothing connected"),
        Row("Send to TV", "Cast, AirPlay, mirroring, Spotify Connect", "Open", run = { openScreen("send") }),
        flip("HDMI control", "cec", "Lets the TV and console control each other"),
        flip("Turn on with the console", "cecOn"), flip("Turn off the console with the TV", "cecOff"),
        Row("Open Inputs", value = "Open", run = { openScreen("inputs"); li = 0 })
    )
    "remote" -> listOf(
        Row("Remote map", "What every key does", "Open", run = { openScreen("remotemap") }),
        go("Pair a remote or accessory", "Pair", "Simulated: the TV would search for Bluetooth devices"),
        info("Paired remote", "TV remote"),
        list("Blue key opens", "blue", listOf("Nothing", "Spotify", "Settings", "Inputs")),
        info("Red key opens", "PlayStation"), info("Green key opens", "Mirror Mac"), info("Yellow key opens", "Play Store"),
        flip("Number keys open apps", "numKeys", "Needs testing on your TV"),
        flip("Mic button", "voiceBtn")
    )
    "sleep" -> listOf(
        list("Sleep timer", "timer", listOf("Off", "30 minutes", "1 hour", "2 hours", "At midnight")),
        list("Turn off with no signal", "noSignal", listOf("Never", "15 minutes", "30 minutes")),
        list("Turn off when idle", "autoOff", listOf("Never", "2 hours", "4 hours", "8 hours")),
        list("When the TV turns on", "powerOn", listOf("Home", "Last input", "PlayStation")),
        flip("Energy saver", "energy", "Dims the backlight a little"),
        Row("Restart the TV", value = "Restart", run = { confirmRestart() })
    )
    "apps" -> listOf(
        Row("See all apps", value = "Open", run = { screen = "apps"; gi = 0 }),
        flip("Update apps automatically", "autoUpdate"),
        go("App permissions", "Open", "Simulated: opens the TV’s permissions list"),
        go("Clear app caches", "Clear", "Simulated: caches cleared"),
        Row("Google TV home", "Still installed, for voice search and casting", "Open", run = { tell("Opening Google TV"); sys.openGoogleHome() })
    )
    "storage" -> listOf(
        info("Used on this TV", "[Used] of [Total] GB", "Comes from the TV"),
        go("Free up space", "Open", "Simulated: shows the largest apps"),
        info("USB drive", "None connected")
    )
    "language" -> listOf(
        list("Language", "language", listOf("English", "עברית")),
        list("Keyboard", "keyboard", listOf("English", "Hebrew")),
        flip("Set time automatically", "autoTime"),
        list("Time zone", "zone", listOf("Jerusalem", "London", "New York")),
        Row("Clock", value = if (h24) "24-hour" else "12-hour", run = { h24 = !h24; save() })
    )
    "access" -> listOf(
        flip("Captions", "captions"),
        list("Caption size", "capSize", listOf("Small", "Medium", "Large")),
        flip("High-contrast text", "contrastText"),
        flip("Screen reader", "reader", "Reads what’s on screen aloud"),
        flip("Audio description", "audioDesc", "When the app offers it")
    )
    "parental" -> listOf(
        flip("Use a PIN", "pinOn"),
        flip("Lock apps with the PIN", "appLock"),
        list("Age limit", "rating", listOf("No limit", "18", "16", "12", "7"))
    )
    "privacy" -> listOf(
        flip("Microphone", "mic", "Needed for voice search"),
        flip("Location", "location", "Used for the weather"),
        flip("Share usage data", "usage"),
        flip("Personalised ads", "adsPersonal")
    )
    "accounts" -> listOf(
        info("Signed in as", "[Your Google account]"),
        go("Add an account", "Add", "Simulated: opens Google sign-in"),
        go("Sign out", "Sign out", "Simulated: asks you to confirm first")
    )
    "developer" -> listOf(
        flip("USB debugging", "usbDebug"),
        flip("Wireless debugging", "wirelessDebug", if (tb("wirelessDebug")) "Connect to 192.168.1.24:5555" else "For installing and testing over the network"),
        flip("Stay awake", "stayAwake"),
        flip("Show layout bounds", "bounds"),
        page("Running services", "Open", "Opens Android’s running services page", Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS),
        page("All developer options", "Open", "Opens Android’s developer options", Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
    )
    "links" -> listOf(
        page("Google TV settings", "Open", "Opens Google TV’s settings", Settings.ACTION_SETTINGS),
        page("TV picture settings", "Open", "Opens the TV’s picture settings", Settings.ACTION_DISPLAY_SETTINGS),
        page("TV sound settings", "Open", "Opens the TV’s sound settings", Settings.ACTION_SOUND_SETTINGS),
        page("Wi-Fi and Bluetooth", "Open", "Opens the TV’s connection settings", Settings.ACTION_WIFI_SETTINGS),
        page("Accessibility", "Open", "Opens the TV’s accessibility settings", Settings.ACTION_ACCESSIBILITY_SETTINGS),
        Row("Google TV home", "Still installed, for voice search and casting", "Open", run = { tell("Opening Google TV"); sys.openGoogleHome() })
    )
    else -> listOf(
        Row("Software update", value = updating.ifEmpty { "Check now" }, run = { checkUpdate() }),
        Row("Device details", "Model, Android version, memory and more", "Open", run = { openInfo("device") }),
        Row("TV clean-up", "What comes off the TV, and what stays hidden", "Not started", run = { openInfo("cleanup") }),
        info("Model", "Haier H50S80EUX"),
        info("Android", "14"),
        info("This home screen", "Prototype"),
        Row("Restart the TV", value = "Restart", run = { confirmRestart() }),
        Row("Reset the TV", "Erases everything on it", "Reset", run = { openReset() })
    )
}

fun RoomTv.sheetRows(): List<Row> {
    val id = sheet ?: return emptyList()
    val inDock = id in dock
    return buildList {
        if (inDock) add(Row("Move", run = { val i = dock.indexOf(id); sheet = null; moving = true; screen = "home"; zone = "apps"; ai = i; tell("◀ ▶ to move, OK to drop") }))
        if (inDock) add(Row("Remove from Home", run = { dock = dock - id; sheet = null; ai = 0; save(); tell("It’s still in All apps") }))
        if (!inDock) add(Row(if (dock.size < DOCK_SLOTS) "Add to Home" else "Home is full, remove one first", run = {
            if (dock.size < DOCK_SLOTS) { dock = dock + id; sheet = null; save(); tell("Added to Home") }
        }))
        add(Row("App info", run = { openInfo(id, screen) }))
        add(Row("Cancel", run = { sheet = null }))
    }
}

fun RoomTv.infoFor(id: String): InfoPage = when (id) {
    "netinfo" -> InfoPage(
        "Network details", "Android keeps MAC addresses from normal apps, so on the TV those come from its own page or the cable connection.",
        listOf(
            InfoGroup("Wi-Fi", listOf("Status" to (if (tb("wifi")) "Connected" else "Off"), "Network name" to ts("network"), "Security" to "WPA2-Personal",
                "Band" to "5 GHz", "Frequency" to "5180 MHz", "Signal" to "−52 dBm", "Link speed" to "433 Mbps", "Wi-Fi MAC" to "AA:BB:CC:DD:EE:01", "MAC type" to "Device MAC")),
            InfoGroup("IP", listOf("IPv4 address" to "192.168.1.24", "Subnet mask" to "255.255.255.0", "Gateway" to "192.168.1.1", "DNS 1" to "192.168.1.1",
                "DNS 2" to "8.8.8.8", "IPv6" to "fe80::a8bb:ccff:fedd:ee01", "Proxy" to "None", "IP settings" to "DHCP")),
            InfoGroup("Other hardware", listOf("Ethernet" to "No cable", "Ethernet MAC" to "AA:BB:CC:DD:EE:02", "Bluetooth" to (if (tb("bluetooth")) "On" else "Off"),
                "Bluetooth MAC" to "AA:BB:CC:DD:EE:03", "Device name" to ts("name")))
        ),
        listOf("Wi-Fi settings", "Forget network")
    )
    "device" -> InfoPage(
        "Device details", "Model, Android version, chip and memory are from your brief. The rest are sample values until they’re read from the TV.",
        listOf(
            InfoGroup("TV", listOf("Device name" to ts("name"), "Model" to "Haier H50S80EUX", "Screen" to "50″ QLED", "Serial number" to "[Read from the TV]", "Tuner" to "Built in", "HDMI" to "4 ports")),
            InfoGroup("Software", listOf("Android" to "14", "Interface" to "Google TV", "Security patch" to "[Read from the TV]", "Build number" to "[Read from the TV]", "Kernel" to "[Read from the TV]", "This home screen" to "Prototype")),
            InfoGroup("Hardware", listOf("Chip" to "MediaTek", "Memory" to "1.8 GB", "Memory free" to "About 480 MB", "Storage" to "[Read from the TV]", "Bluetooth" to "5.1", "Speakers" to "2 × 12 W"))
        ),
        listOf("Rename this TV", "Software update")
    )
    "cleanup" -> InfoPage(
        "TV clean-up", "Not started. Nothing has changed on your TV. Every step asks you first and can be undone.",
        listOf(
            InfoGroup("Remove now", listOf("Haier tab" to "com.haier.oemtabprovider", "Sponsored rows" to "com.mediatek.tv.launcher.partner",
                "Viewing tracking" to "tv.anoki.acr.anokiacroptin", "Retail demo" to "com.mediatek.tv.retaildemo", "Ginga" to "tv.mopa.ginga",
                "Haier app store" to "com.haier.apps", "Housekeeper" to "com.haier.tvhousekeeper", "Manual" to "com.haier.emanual9603",
                "Haier’s home" to "com.haier.launcher.haiermatrix", "TCL Browser" to "com.tcl.browser")),
            InfoGroup("Remove after ours works", listOf("Settings-key panel" to "Our control center", "Gaming Bar" to "Our game bar",
                "USB player" to "A USB app you pick", "Bluetooth speaker" to "Only if you give it up", "System updater" to "Your choice")),
            InfoGroup("Stays, hidden", listOf("TV centre, settings, tuner" to "Keep", "HDMI and antenna input" to "Keep", "Remote and pairing" to "Keep",
                "Backlight and factory" to "Keep", "hOn and smart device" to "Keep", "First-run wizard" to "Keep", "Everything from Google" to "Keep"))
        ),
        listOf("Show undo list", "Show checklist")
    )
    "checklist" -> InfoPage(
        "After every change", "Not run yet. If anything fails, that change is undone straight away.",
        listOf(
            InfoGroup("Watching", listOf("TV starts normally", "Home works", "PS5 on HDMI 1, with sound", "Antenna channels play", "USB player opens").map { it to "Not tested" }),
            InfoGroup("Remote and voice", listOf("Arrows, OK, Back, Home", "Mic, Settings, Input", "Keys 1–9", "Colour and app keys", "Volume", "Voice search").map { it to "Not tested" }),
            InfoGroup("Connections and settings", listOf("Casting from a phone", "Wi-Fi reconnects", "Bluetooth pairs", "Settings opens", "Picture and sound open").map { it to "Not tested" })
        ),
        listOf("Back to clean-up")
    )
    else -> {
        val a = APP_BY_ID[id] ?: APP_BY_ID.getValue("netflix")
        InfoPage(
            a.name, "App details work like Android’s. On the TV, these actions open its own app page.",
            listOf(
                InfoGroup("App", listOf("Version" to "[Read from the TV]", "Package" to a.pkg, "Type" to a.where, "Installed from" to "Play Store")),
                InfoGroup("Storage", listOf("App size" to (APPINFO_SIZE[id] ?: "[Read from the TV]"), "Data" to "[Read from the TV]", "Cache" to "[Read from the TV]")),
                InfoGroup("Access", listOf("Notifications" to "Allowed", "Microphone" to "Not used", "On Home" to (if (id in dock) "Yes" else "No")))
            ),
            listOf("Open", "Force stop", "Clear cache", "Clear data", "Uninstall")
        )
    }
}

/** What an info page's buttons really do. App pages open the app or Android's own app page. */
fun RoomTv.pressInfoAct(i: Int) {
    val id = infoId ?: return
    val label = infoFor(id).acts[i]
    val app = APP_BY_ID[id]
    when {
        app != null && label == "Open" -> pressDock(id)
        app != null -> openAppDetails(app.pkg)
        label == "Wi-Fi settings" -> openPage("Opens the TV’s connection settings", Settings.ACTION_WIFI_SETTINGS)
        else -> tell(NOT_CONNECTED_SAY)
    }
}
