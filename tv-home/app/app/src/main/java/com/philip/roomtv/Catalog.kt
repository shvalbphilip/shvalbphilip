package com.philip.roomtv

// Everything the screens show, ported from the approved Calm Nature prototype (prototype/Nature.dc.html).

data class App(val id: String, val name: String, val mono: String, val where: String, val pkg: String)

/** The app the Movies tile opens: Jellyfin's Android TV app. Change this one line to use Plex (com.plexapp.android) instead. */
const val MOVIES_PKG = "org.jellyfin.androidtv"
const val MOVIES_NAME = "Jellyfin"

/** Names and order for the apps we know. All apps only shows the ones really installed (see [loadApps]). */
private val CATALOG: List<App> = listOf(
    App("netflix", "Netflix", "N", "Series and films", "com.netflix.ninja"),
    App("youtube", "YouTube", "Y", "Video", "com.google.android.youtube.tv"),
    App("prime", "Prime Video", "P", "Series and films", "com.amazon.amazonvideo.livingroom"),
    App("disney", "Disney+", "D+", "Series and films", "com.disneyplus.mea"),
    App("max", "HBO Max", "HBO", "Series and films", "com.wbd.stream"),
    App("spotify", "Spotify", "S", "Music", "com.spotify.tv.android"),
    App("twelve", "12+", "12+", "Israeli TV", "com.keshet.mako.VODAndroidTV"),
    App("thirteen", "13", "13", "Israeli TV", "com.applicaster.iReshet"),
    App("kan", "Kan Box", "K", "Israeli TV", "com.applicaster.il.ch1"),
    App("cellcom", "Cellcom TV", "C", "Live and on demand", "com.cellcom.cellcom_tv"),
    App("stremio", "Stremio", "St", "Video", "com.stremio.one"),
    App("chrome", "Chrome", "Ch", "Web, works best with a pointer", "com.android.chrome"),
    App("ytmusic", "YouTube Music", "YM", "Music", "com.google.android.youtube.tvmusic"),
    App("store", "Play Store", "PS", "Get more apps", "com.android.vending"),
    App("appletv", "Apple TV", "TV", "Not chosen yet", "com.apple.atve.androidtv.appletv"),
    App("iqiyi", "iQIYI", "iQ", "Not chosen yet", "com.iqiyi.i18n.tv"),
    App("tcl", "TCL Browser", "TB", "Web, not chosen yet", "com.tcl.browser"),
    App("gtv", "Google TV", "G", "Original home screen", "com.google.android.apps.tv.launcherx"),
    App("movies", "Movies", "M", "Your movie library", MOVIES_PKG)
)
/** Every app the screens can name: the catalogue plus anything else found on the TV. */
val APP_BY_ID: MutableMap<String, App> = CATALOG.associateBy { it.id }.toMutableMap()

/** All apps, as installed: known apps in catalogue order, then the rest by name. Starts as the catalogue until [loadApps] runs. */
var APPS: List<App> = CATALOG
    private set

/** The TV maker's and chip maker's own apps, plus pieces Room TV already covers elsewhere (Settings, Live TV, USB). */
private val HIDDEN_PREFIXES = listOf("com.haier.", "com.mediatek.", "com.cvte.", "com.telink.", "com.android.tv.settings", "com.philip.roomtv")

/** Reads the TV's launcher apps and rebuilds All apps. Safe to call again whenever Room TV comes back to the front. */
fun loadApps(sys: TvSystem) {
    val found = sys.launcherApps().filterKeys { pkg -> HIDDEN_PREFIXES.none { pkg.startsWith(it) } }
    if (found.isEmpty()) return // the emulator or a failed query: keep the catalogue
    val known = CATALOG.filter { it.pkg in found }
    val knownPkgs = known.map { it.pkg }.toSet()
    val extra = found.filterKeys { it !in knownPkgs }.map { (pkg, label) -> App(pkg, label, monogram(label), "Installed app", pkg) }.sortedBy { it.name.lowercase() }
    extra.forEach { APP_BY_ID[it.id] = it }
    APPS = known + extra
}

private fun monogram(label: String): String {
    val words = label.split(' ', '-', '_').filter { it.isNotBlank() }
    return if (words.size >= 2) "${words[0][0]}${words[1][0]}".uppercase() else label.take(2).replaceFirstChar { it.uppercase() }
}
val DEFAULT_DOCK = listOf("netflix", "youtube", "prime", "disney", "max", "spotify", "twelve", "thirteen", "kan", "movies")
const val DOCK_SLOTS = 10

const val AIRPLAY_PKG = "com.boost.airplay.receiver"
const val TV_CENTRE_PKG = "com.mediatek.tv.oneworld.tvcenter"
const val USB_PLAYER_PKG = "com.mediatek.wwtv.mediaplayer"

data class City(val city: String, val cond: String, val t: Int, val hi: Int, val lo: Int, val hum: String, val wind: String)

// Sample weather, shown until the first Open-Meteo reading arrives (see Weather.kt).
val CITIES = listOf(
    City("Tel Aviv", "Clear night", 19, 24, 17, "62%", "11 km/h"),
    City("Netanya", "Clear night", 18, 23, 16, "66%", "14 km/h"),
    City("Jerusalem", "Clear night", 14, 20, 12, "48%", "9 km/h"),
    City("Haifa", "Cloudy", 18, 22, 16, "70%", "17 km/h")
)

val SCENES = listOf("photo", "mountains", "sea", "forest")
val SCENE_NAMES = mapOf("photo" to "Daily photo", "mountains" to "Mountains", "sea" to "Sea", "forest" to "Forest")

data class Cat(val id: String, val name: String, val about: String)

val CATS = listOf(
    Cat("home", "Home screen", "What Home looks like."),
    Cat("weather", "Weather", "The weather on Home and its full page."),
    Cat("features", "Features", "Optional extras. Turn on only what you want."),
    Cat("android", "All Android settings", "The whole Android TV settings tree, the way Android organises it."),
    Cat("slideshow", "Slideshow", "Starts on Home when you leave the TV alone. Never during an app, a game or an input."),
    Cat("picture", "Picture", "How the image looks. Brightness previews live here."),
    Cat("sound", "Sound", "How the TV sounds, and where the sound goes."),
    Cat("display", "Display", "Resolution, screen fit and game settings."),
    Cat("network", "Network", "Wi-Fi and wired internet."),
    Cat("devices", "Inputs and devices", "What’s plugged in, and how it talks to the TV."),
    Cat("remote", "Remote", "Your remote, its buttons and Bluetooth accessories."),
    Cat("sleep", "Power and sleep", "What happens when nobody’s pressing anything."),
    Cat("apps", "Apps", "Installed apps, updates and permissions."),
    Cat("storage", "Storage", "Space on the TV and USB drives."),
    Cat("language", "Language and time", "Language, keyboard, date and time."),
    Cat("access", "Accessibility", "Captions and easier viewing."),
    Cat("parental", "Parental controls", "Limit what can be opened without a PIN."),
    Cat("privacy", "Privacy", "What the TV may use and share."),
    Cat("accounts", "Accounts", "The Google account on this TV."),
    Cat("system", "System", "Updates, device details, restart and reset."),
    Cat("developer", "Developer options", "The Android tools underneath. Handle with care."),
    Cat("links", "TV system settings", "Whatever only the TV can change opens its own page.")
)

fun catIndex(id: String) = CATS.indexOfFirst { it.id == id }

// Settings opens on the nine things people change most. Everything else is one level down, under More.
val HUB_MAIN = listOf("picture", "sound", "network", "devices", "remote", "home", "slideshow", "sleep", "more")
val HUB_MORE = listOf("weather", "features", "apps", "storage", "language", "access", "parental", "privacy", "accounts", "system", "android", "developer", "links")

// The Android TV settings tree. `to` opens a page, `on` is a switch, `opts` cycles, `v` is read-only.
data class ARow(
    val l: String, val n: String = "", val to: String? = null, val info: String? = null, val go: String? = null,
    val on: String? = null, val d: Boolean = false, val opts: List<String>? = null, val v: String? = null
)

data class ANode(val title: String, val rows: List<ARow>)

private fun opens(vararg labels: String) = labels.map { ARow(it, v = "Open") }

val ANDROID: Map<String, ANode> = mapOf(
    "root" to ANode("Android settings", listOf(
        ARow("Network and internet", "Wi-Fi, Ethernet, proxy, IP and MAC", to = "network"),
        ARow("Accounts and sign-in", "Google account and sync", to = "accounts"),
        ARow("Apps", "All apps, permissions, defaults, special access", to = "apps"),
        ARow("Device preferences", "Display, sound, storage, language, power and more", to = "device"),
        ARow("Remotes and accessories", "Bluetooth devices and pairing", to = "remotes"),
        ARow("Security and restrictions", "Unknown sources, screen lock, certificates", to = "security"),
        ARow("Developer options", "USB and wireless debugging, and every debug tool", to = "developer"),
        ARow("About", "Android version, build, kernel and status", to = "about"),
        ARow("Help and feedback", v = "Open")
    )),
    "network" to ANode("Network and internet", listOf(
        ARow("Wi-Fi", on = "wifi", d = true), ARow("Connected network", v = "Home Wi-Fi"),
        ARow("Full network details", "IP, gateway, DNS, signal, every MAC", info = "netinfo"),
        ARow("Available networks", v = "Scan"), ARow("Add new network", v = "Add"),
        ARow("Wi-Fi scanning always available", on = "scan", d = false),
        ARow("Proxy", opts = listOf("None", "Manual", "Auto-config")), ARow("IP settings", opts = listOf("DHCP", "Static")),
        ARow("Private DNS", opts = listOf("Automatic", "Off", "Hostname")),
        ARow("VPN", v = "None"), ARow("Ethernet", v = "No cable"), ARow("Data usage", v = "Open")
    )),
    "accounts" to ANode("Accounts and sign-in", listOf(
        ARow("[Your Google account]", v = "Signed in"), ARow("Sync apps", on = "sync", d = true),
        ARow("Add account", v = "Add"), ARow("Remove account", v = "Remove")
    )),
    "apps" to ANode("Apps", listOf(
        ARow("See all apps", "Opens one app’s full details", info = "netflix"), ARow("Recently opened", v = "Open"),
        ARow("App permissions", to = "perms"), ARow("Special app access", to = "special"),
        ARow("Default apps", to = "defaults"), ARow("Security", "Google Play Protect", v = "Open")
    )),
    "perms" to ANode("App permissions", opens(
        "Body sensors", "Calendar", "Camera", "Contacts", "Files and media", "Location", "Microphone",
        "Music and audio", "Notifications", "Phone", "Photos and videos", "Physical activity"
    )),
    "special" to ANode("Special app access", opens(
        "Accessibility", "All files access", "Device admin apps", "Display over other apps", "Do Not Disturb access",
        "Install unknown apps", "Modify system settings", "Notification access", "Picture-in-picture",
        "Schedule exact alarms", "Unrestricted data", "Usage access"
    )),
    "defaults" to ANode("Default apps", listOf(
        ARow("Home app", "The brief keeps Google’s home installed underneath", opts = listOf("Room TV", "Google TV")),
        ARow("Browser", opts = listOf("None", "Chrome", "TCL Browser")), ARow("Assistant", v = "Google Assistant"),
        ARow("Opening links", v = "Open")
    )),
    "device" to ANode("Device preferences", listOf(
        ARow("About", to = "about"), ARow("Date and time", to = "datetime"), ARow("Language", opts = listOf("English", "עברית")),
        ARow("Keyboard", to = "keyboard"), ARow("Inputs", go = "inputs"), ARow("Power and energy", to = "power"),
        ARow("Picture", v = "Open"), ARow("Screen", to = "screen"), ARow("Sound", go = "soundc"), ARow("Storage", to = "storage"),
        ARow("Home screen", v = "Open"), ARow("Google Assistant", v = "Open"), ARow("Chromecast built-in", to = "cast"),
        ARow("Screen saver", v = "Open"), ARow("Location", on = "loc", d = true), ARow("Usage and diagnostics", on = "diag", d = false),
        ARow("Accessibility", to = "accessibility"), ARow("Reset", to = "reset")
    )),
    "datetime" to ANode("Date and time", listOf(
        ARow("Automatic date and time", on = "autotime", d = true), ARow("Set date", v = "3 Nov 2026"), ARow("Set time", v = "21:47"),
        ARow("Time zone", v = "Jerusalem"), ARow("Use 24-hour format", on = "h24a", d = true)
    )),
    "keyboard" to ANode("Keyboard", listOf(
        ARow("Current keyboard", v = "Gboard"), ARow("Gboard settings", v = "Open"), ARow("Manage keyboards", v = "Open"),
        ARow("Voice typing", on = "voicetype", d = true), ARow("Autofill service", v = "Google")
    )),
    "power" to ANode("Power and energy", listOf(
        ARow("When TV turns on", opts = listOf("Home", "Last input", "HDMI 1")),
        ARow("Energy modes", opts = listOf("Optimised", "Low power", "Network wake")),
        ARow("Turn off display after", opts = listOf("Never", "15 minutes", "30 minutes", "1 hour")),
        ARow("Sleep after", opts = listOf("Never", "2 hours", "4 hours", "8 hours"))
    )),
    "screen" to ANode("Screen", listOf(
        ARow("Resolution", opts = listOf("Auto", "4K", "1080p", "720p")), ARow("Dynamic range", opts = listOf("Auto", "Match content", "SDR")),
        ARow("Match frame rate", on = "matchfr", d = false), ARow("Display size and overscan", v = "Open"),
        ARow("Font size", opts = listOf("Default", "Large", "Largest")), ARow("Display size", opts = listOf("Default", "Large"))
    )),
    "storage" to ANode("Storage", listOf(
        ARow("Internal storage", v = "[Read from the TV]"), ARow("Apps", v = "[Read from the TV]"),
        ARow("Photos, videos and audio", v = "[Read from the TV]"), ARow("Downloads", v = "[Read from the TV]"),
        ARow("Cached data", v = "Clear"), ARow("System", v = "[Read from the TV]"), ARow("Removable storage", v = "None connected"),
        ARow("Free up storage", v = "Open")
    )),
    "cast" to ANode("Chromecast built-in", listOf(
        ARow("Device name", v = "Philip’s room TV"), ARow("Let others control your cast media", opts = listOf("Always", "While casting", "Never")),
        ARow("Open source licences", v = "Open"), ARow("Version", v = "[Read from the TV]")
    )),
    "accessibility" to ANode("Accessibility", listOf(
        ARow("Accessibility shortcut", on = "a11ysc", d = false), ARow("Captions", on = "cap", d = false),
        ARow("High-contrast text", on = "hct", d = false), ARow("Text to speech", v = "Open"), ARow("TalkBack", on = "talkback", d = false),
        ARow("Switch Access", on = "switch", d = false), ARow("Colour correction", on = "daltonizer", d = false),
        ARow("Colour inversion", on = "invert", d = false), ARow("Audio description", on = "ad", d = false),
        ARow("Room TV controls", "Our Home-button service", on = "rtvsvc", d = true)
    )),
    "reset" to ANode("Reset", listOf(
        ARow("Reset Wi-Fi, mobile and Bluetooth", v = "Asks first"), ARow("Reset app preferences", v = "Asks first"),
        ARow("Factory reset", "Erases everything. Not part of the clean-up plan", v = "Asks first")
    )),
    "remotes" to ANode("Remotes and accessories", listOf(
        ARow("Pair remote or accessory", v = "Pair"), ARow("TV remote", v = "Connected"), ARow("Bluetooth", on = "bta", d = true),
        ARow("Bluetooth name", v = "Philip’s room TV"), ARow("Bluetooth MAC", v = "AA:BB:CC:DD:EE:03"),
        ARow("Set up remote buttons", go = "remotemap")
    )),
    "security" to ANode("Security and restrictions", listOf(
        ARow("Unknown sources", "Per app, under Install unknown apps", to = "special"), ARow("Verify apps", on = "verify", d = true),
        ARow("Screen lock", v = "None"), ARow("Restricted profile", v = "Create"), ARow("Encryption", v = "Encrypted"),
        ARow("Trusted credentials", v = "Open"), ARow("User credentials", v = "Open"), ARow("Install a certificate", v = "Open"),
        ARow("Device admin apps", v = "Open")
    )),
    "developer" to ANode("Developer options", listOf(
        ARow("USB debugging", on = "usbd", d = false), ARow("Wireless debugging", "Connect port changes after every restart", on = "wdbg", d = true),
        ARow("Paired devices", v = "Open"), ARow("Stay awake", on = "stay", d = false), ARow("Running services", to = "running"),
        ARow("Memory", v = "About 480 MB free of 1.8 GB"), ARow("Bug report", v = "Take"), ARow("Select debug app", v = "None"),
        ARow("Show layout bounds", on = "lb", d = false), ARow("Show touches and pointer", on = "pointer", d = false),
        ARow("Window animation scale", opts = listOf("1×", "0.5×", "Off")), ARow("Transition animation scale", opts = listOf("1×", "0.5×", "Off")),
        ARow("Animator duration scale", opts = listOf("1×", "0.5×", "Off")), ARow("Profile GPU rendering", on = "gpu", d = false),
        ARow("Force GPU rendering", on = "fgpu", d = false), ARow("Don’t keep activities", on = "dka", d = false),
        ARow("Background process limit", opts = listOf("Standard", "At most 2", "At most 1")),
        ARow("Logger buffer size", opts = listOf("256 KB", "1 MB", "4 MB"))
    )),
    "running" to ANode("Running services", listOf(
        ARow("Sample only", "The real list and sizes come from the TV", v = ""), ARow("Room TV", v = "[Read from the TV]"),
        ARow("Google TV home", v = "[Read from the TV]"), ARow("Google Play services", v = "[Read from the TV]"),
        ARow("Gboard", v = "[Read from the TV]"), ARow("Android system", v = "[Read from the TV]")
    )),
    "about" to ANode("About", listOf(
        ARow("Device details", "Model, chip and memory", info = "device"), ARow("Network details", "IP and MAC addresses", info = "netinfo"),
        ARow("Device name", v = "Philip’s room TV"), ARow("Model", v = "H50S80EUX"), ARow("Android TV OS version", v = "14"),
        ARow("Android security patch", v = "[Read from the TV]"), ARow("Kernel version", v = "[Read from the TV]"),
        ARow("Build", "On Android, pressing OK seven times turns on developer options", v = "[Read from the TV]"),
        ARow("System update", v = "Check"), ARow("Status", "IP, MAC, serial, uptime", v = "Open"),
        ARow("Legal information", v = "Open"), ARow("Restart", v = "Asks first")
    ))
)

val SOUND_EQ = mapOf(
    "User" to listOf(50, 50, 50, 50, 50), "Standard" to listOf(55, 50, 50, 55, 50), "Night" to listOf(30, 45, 65, 45, 30),
    "Sports" to listOf(60, 45, 65, 60, 55), "Movie" to listOf(70, 55, 50, 55, 65), "Music" to listOf(65, 55, 45, 55, 65),
    "News" to listOf(30, 50, 75, 55, 35)
)
val EQ_BANDS = listOf("100 Hz", "300 Hz", "1 kHz", "3 kHz", "10 kHz")

data class Notif(val id: String, val label: String, val note: String)

val FIRST_NOTIFS = listOf(
    Notif("n1", "AirPlay session ends soon", "The free receiver stops after about 15 minutes"),
    Notif("n2", "PlayStation 5 connected", "HDMI 1"),
    Notif("n3", "Spotify is playing", "Now playing appears after the one-time permission")
)

val REMOTE_MAP = listOf(
    "◀ ▲ ▼ ▶" to "Move", "OK" to "Open. Hold for app options", "Back" to "One level back",
    "Home" to "This screen. Long-press may open Google Home", "Mic" to "Google voice, or Claude if you choose",
    "Settings" to "Control center (to test)", "Input" to "Inputs (to test)", "Volume" to "Handled by the TV",
    "1–9" to "Open your dock apps (to test)", "Red" to "PlayStation 5 (to test)", "Green" to "Send to TV (to test)",
    "Yellow" to "Play Store (to test)", "Blue" to "Your choice", "Netflix, YouTube, Prime" to "Open those apps",
    "YouTube Music" to "Spotify instead (to test)"
)

val APPINFO_SIZE = mapOf("netflix" to "142 MB", "youtube" to "96 MB", "spotify" to "88 MB")

val TV_DEFAULTS: Map<String, Any> = mapOf(
    "mode" to "Standard", "backlight" to 60, "brightness" to 50, "contrast" to 50, "colour" to 50, "sharp" to 20,
    "temp" to "Normal", "motion" to false, "hdr" to "Auto",
    "volume" to 14, "uiSounds" to true, "soundMode" to "Standard", "balance" to 50, "dialogue" to false, "output" to "TV speakers", "digital" to "Auto",
    "res" to "Auto", "fit" to "Auto", "gameMode" to true, "hdmiFormat" to "Standard",
    "wifi" to true, "network" to "Home Wi-Fi", "wake" to false,
    "hdmi1" to "PlayStation", "cec" to true, "cecOn" to true, "cecOff" to true,
    "voiceBtn" to true, "numKeys" to true, "blue" to "Nothing",
    "timer" to "Off", "noSignal" to "30 minutes", "autoOff" to "4 hours", "powerOn" to "Home", "saver" to "10 minutes", "energy" to false,
    "autoUpdate" to true, "language" to "English", "keyboard" to "English", "autoTime" to true, "zone" to "Jerusalem",
    "captions" to false, "capSize" to "Medium", "contrastText" to false, "reader" to false, "audioDesc" to false,
    "pinOn" to false, "appLock" to false, "rating" to "No limit",
    "usage" to false, "mic" to true, "location" to true, "adsPersonal" to false,
    "saverSource" to "Nature photos", "saverEvery" to "30 seconds", "saverInfo" to true, "saverSleep" to "2 hours",
    "claudeHome" to true, "claudeMic" to false,
    "saverBuddy" to true, "shelfOn" to false, "autoBright" to false, "autoVol" to false, "night" to false, "adaptive" to false,
    "surround" to "Dolby Atmos", "lipsync" to 30, "crosshair" to false, "bluetooth" to true,
    "usbDebug" to false, "wirelessDebug" to false, "stayAwake" to false, "bounds" to false,
    "name" to "Philip’s room TV", "btDevice" to "None connected"
)

val EVERY_MS = linkedMapOf("10 seconds" to 10_000L, "30 seconds" to 30_000L, "1 minute" to 60_000L, "5 minutes" to 300_000L)
val SAVER_AFTER_MS = mapOf("5 minutes" to 300_000L, "10 minutes" to 600_000L, "30 minutes" to 1_800_000L)
val SAVER_SLEEP_MS = mapOf("1 hour" to 3_600_000L, "2 hours" to 7_200_000L, "4 hours" to 14_400_000L)

data class ClaudeAsk(val q: String, val a: String = "", val did: String? = null, val weather: Boolean = false, val voice: Boolean = false)

// Written in advance, as in the prototype. A real Claude needs an API key and is a separate step.
val CLAUDE_ASKS = listOf(
    ClaudeAsk("Give me a line for a new song", "“The room keeps the light you left on.” Want it sadder, or want a second line?"),
    ClaudeAsk("Help me pick something to watch", "Tell me your mood and how long you’ve got. For something short and light, I’d start on Netflix. Want me to open it?", did = "netflix"),
    ClaudeAsk("What’s the weather tomorrow?", weather = true),
    ClaudeAsk("Turn the TV off at midnight", "Done. The TV turns off at midnight.", did = "timer"),
    ClaudeAsk("Switch to my PlayStation", "Switching to HDMI 1.", did = "ps"),
    ClaudeAsk("Talk instead", voice = true)
)

val RANGE = mapOf("backlight" to 100, "brightness" to 100, "contrast" to 100, "colour" to 100, "sharp" to 100, "volume" to 100, "balance" to 100, "lipsync" to 100)
val NETWORKS = listOf("Home Wi-Fi", "Home Wi-Fi 5G", "Neighbour-2.4", "Guest")
val S_APPS = listOf("Netflix", "YouTube", "Disney+", "Spotify", "PlayStation")
val S_VOL = listOf("quiet", "normal", "loud")
val S_OFF = listOf("in 30 minutes", "in 1 hour", "at midnight", "never")

/** The first index of a window of [size] items that keeps [i] in view, like the prototype's win(). */
fun win(i: Int, n: Int, size: Int): Int = maxOf(0, minOf(maxOf(0, i - size / 2), maxOf(0, n - size)))
