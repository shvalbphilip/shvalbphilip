# Room TV: the Android TV app

Philip's own home screen for the Haier TV, built from the approved **Calm Nature** design (`room-tv-calm-nature.zip`: `HANDOFF.md`, `screens/`, `prototype/`). The prototype's logic in `Nature.dc.html` and its styling in `nature.css` are the source of truth; this app is a port of both.

## What is here

| File | What it is |
|---|---|
| `app/src/main/java/com/philip/roomtv/Catalog.kt` | Apps, dock, settings pages, the Android tree, sample weather, defaults. Ported from the prototype's constants. |
| `RoomTv.kt` | The whole screen's state and behaviour (the prototype's Component class). |
| `RoomTvRows.kt` | The rows of every Settings page, panel, Control center tile and info page. |
| `RoomTvKeys.kt` | What every remote key does on every screen (the prototype's `onKey`). |
| `TvSystem.kt` | The only file that talks to the TV: launch apps, list and switch HDMI inputs, volume, open Android pages, app banners. |
| `Store.kt` | Saves Philip's choices (dock order, background, city, every switch) across restarts. |
| `MainActivity.kt` | Turns remote keys into the names the logic expects. Holding OK opens app options. |
| `HomeKeyService.kt` | The accessibility service that sends the Home button here. Off until Philip turns it on. |
| `ui/Theme.kt` | The tokens from `nature.css`, the two bundled fonts, and the 1920×1080 canvas that scales to the TV. |
| `ui/Scenes.kt` | Mountains, Sea and Forest, drawn from the prototype's SVG paths. The monkey helper. |
| `ui/Parts.kt`, `ui/*Screen*.kt` | Every screen, in the prototype's sizes. |
| `app/src/main/res/font/` | Bricolage Grotesque and Manrope (SIL Open Font Licence), shipped inside the app. |

Package name: `com.philip.roomtv`. Minimum Android 12 (API 31); built against Android 14 (API 34).

## Build on the Mac

Needs Java 17 and the Android SDK (installed on 3 Nov 2026 with Homebrew: `openjdk@17`, `android-commandlinetools`, platform `android-34`, build-tools `34.0.0`).

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17 ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
./gradlew assembleDebug
```

The app lands at `app/build/outputs/apk/debug/app-debug.apk`.

## Install on the TV (only with Philip's OK)

Wireless debugging only, on the home network. The connect port changes after every restart; read it from the TV's Wireless debugging screen.

```bash
adb connect <tv-ip>:<port>
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n com.philip.roomtv/.MainActivity
```

Then, on the TV: Settings › System › Accessibility › **Room TV controls** › On. From then on the Home button opens Room TV. Google's home stays installed underneath for voice search and casting; `Settings › Apps › Google TV home` opens it.

To undo: turn the service off in the same place, then `adb uninstall com.philip.roomtv`.

## What is real and what is simulated

Real on the TV: launching apps (with their own banners), the dock and All apps, Inputs (HDMI 1–4 state and switching, Live TV, USB player), volume, opening Android's own pages (sound, display, Wi-Fi, accessibility, developer, an app's details), the AirPlay receiver, Google TV home, saved settings, the slideshow after the chosen idle time.

Still simulated, as in the prototype: the weather (sample numbers until Philip picks a city and a source), picture and most sound values (they only open the TV's own pages), network details and MAC addresses, Ask Claude's answers, notifications and now playing (need a one-time permission), the crosshair over HDMI (needs a test on the TV).

## Test early on the TV

Read-only first, with Philip's OK: which remote keys reach the app (Settings, Input, 1–9, colour keys), whether the Home service receives the Home key, and whether the HDMI inputs are listed as "HDMI 1" to "HDMI 4".
