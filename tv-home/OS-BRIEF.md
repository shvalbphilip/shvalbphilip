# Room TV OS — design brief

Hand this to Claude Design together with the design system ("Philip's Room TV", https://claude.ai/artifact/66Vqwta9YoX9mn2xNzmXF6) and the current canvas (https://claude.ai/artifact/GK6put64cYWJsJaikwCn1Q). It lists everything the TV can do, what Philip wants on it, and every screen the new system needs.

## The TV and the room

- Haier H50S80EUX, 50" QLED, Google TV on Android 14, MediaTek chip, 1.8 GB memory (about 480 MB free). Keep animation and blur light; test on the set early.
- Watched from the bed, about three metres away. 1920×1080 design canvas (the real resolution still has to be read from the TV).
- Remote: Haier Google TV remote with arrows, OK, Back, Home, mic, number keys 1–9, four colour keys, and buttons for Netflix, YouTube, Prime Video and YouTube Music.
- Our system sits on top of Google TV. Google's home stays installed underneath so voice search and casting keep working; the Home button opens our screen.

## What Philip wants on it

### Watching

| Where | Apps |
|---|---|
| Dock (keys 1–9) | Netflix, YouTube, Prime Video, Disney+, HBO Max, Spotify, 12+, 13, Kan Box |
| All apps | Cellcom TV, Stremio, Chrome, YouTube Music, Play Store, and whatever Philip installs later |
| Also on the TV, not chosen yet | Apple TV, iQIYI, TCL Browser |

- **Live TV** from the antenna (built-in tuner).
- **HDMI inputs:** four in total. PlayStation 5 on HDMI 1.
- **USB player** for videos and photos on a USB stick.
- **Web browser:** Chrome. Chrome has no TV version in the Play Store; it can be installed from outside the store but is built for touch, so it needs a mouse-like pointer on the remote. Design a browser entry that does not depend on it working well.

### Sending things to the TV, from any device and any app

- **Chromecast built in:** cast from phone apps and from Chrome on the Mac (Cast tab or Cast screen).
- **AirPlay:** Mac and iPhone mirroring through the AirPlay receiver app (the free version stops after about 15 minutes).
- **Screen mirroring** from Android phones and Windows (Miracast).
- **From the phone straight into apps:** YouTube, Netflix and Spotify (Spotify Connect).
- Design one place that says "This TV is ready to receive" and shows each way in, with the TV's name: "Philip's room TV".

### Voice and typing

- Google voice search on the mic button, Google voice typing and the Gboard keyboard. Keep them.
- The AI companion (canvas row D) is the face of voice on our screens.

### Sound: our own sound centre

What the TV's hardware and Haier's software already offer (Haier spec sheet for the H50S80EU, and the backup):

- 2 × 12 W stereo speakers.
- Dolby Atmos and Dolby Digital decoding (the backup shows Haier's Dolby Atmos codec set and Dolby MS12 audio processing), dbx-tv, simulated surround.
- Sound modes: User, Standard, Night, Sports, Movie, Music, News.
- Sound equaliser, auto volume levelling, balance, digital noise reduction.
- "Audio only": screen off, sound on (good for Spotify).
- Outputs: speakers, Bluetooth 5.1 (headphones and speakers), headphone jack, optical, HDMI ARC/eARC.
- Bluetooth speaker mode: the TV plays a phone's audio.

Philip wants a sound centre designed by us: sound modes, an equaliser, auto volume, night mode, output picker and adaptive sound.

### Gaming: our own game bar

What Haier's Gaming Bar is (backup: `com.haier.gamingbar` 2.0.9):

- A main panel that opens over the game, a crosshair overlay service, a receiver that opens it from a remote key, and a start-at-boot receiver.
- Haier lists for this range: crosshair (aiming aid), shadow enhancement, quick game settings.
- The TV's game hardware: HDMI 2.1 with ALLM (switches to game mode by itself) and VRR at 48–60 Hz, "Game" picture mode, DLG 120 Hz, MEMC at 60 Hz, HDMI-CEC (wakes the PS5).

Philip wants our own game bar: an overlay with game info (input, resolution, refresh rate, HDR, VRR and ALLM state), picture and sound shortcuts, crosshair, shadow boost.

### Screen and system

- **Screensaver:** our own, replacing Google's photos-and-art screensaver.
- **Picture:** picture modes, automatic brightness.
- **Remote:** a full remote map designed by us (see the remote table in the design system).
- **Quick panel, notifications, profile, settings:** our own versions of what Google TV's top bar gives today.
- **Smart home:** Haier's hOn service always runs on the TV. Optional, later.

## Screens to design

1. **Home**: Top Shelf, dock of nine, actions row, the companion's greeting (canvas rows A–D).
2. **All apps**: every installed app, dock apps first, room to rearrange.
3. **Inputs and Live TV**: antenna, HDMI 1 (PlayStation) to HDMI 4, USB.
4. **Send to TV**: Cast, AirPlay, screen mirroring, Spotify Connect, with the TV's name and "ready" state.
5. **Companion**: greeting, listening, answering, suggestions (canvas row D).
6. **Sound centre**: modes, equaliser, auto volume, night, Dolby and surround, output, lip-sync delay, audio only.
7. **Picture**: modes, brightness, automatic brightness, game mode.
8. **Game bar**: overlay over the PS5 with game info and quick controls.
9. **Quick panel**: inputs, sound, picture, sleep timer, Bluetooth, Wi-Fi, settings.
10. **Notifications.**
11. **Screensaver**: clock, weather, art, the companion asleep.
12. **Settings hub**: our pages plus links into Google's and Haier's settings.
13. **Remote map**: what every key does, shown on screen.

## What our app can and cannot reach

From web research on Google TV for Android 14 (November 2026) plus the backup. Three kinds:

- **Ours:** our app does it itself, so design it fully.
- **Opens a page:** our button opens Google's or Haier's own settings page. Design the entry point and a preview, not the controls.
- **Not reachable:** only Google or Haier can do it. Leave it out, or show it as a link into Google TV.

| Feature | Kind | What it means for the design |
|---|---|---|
| App list, app banners, launching apps, dock, All apps | Ours | Design fully. |
| HDMI inputs, antenna, input names, connected or not, switching input | Ours | Design fully. A live HDMI preview inside our screen might work; test on the TV. |
| Volume and mute, list of sound outputs | Ours | Design fully. |
| Screensaver | Ours to build | Our own screensaver is possible. Google TV has no menu to pick it, so it is switched on once over the cable connection (a change to the TV that needs Philip's OK). A full-screen idle screen inside our app also works. |
| Now playing (what Spotify or Netflix is playing), notifications | Ours, after a one-time permission | The TV hides the permission page, so it is granted once over the cable connection (needs Philip's OK). |
| Companion voice | Ours | Our app can listen through Google's speech recognition and run simple commands (open app, switch input, mirror). |
| Sound modes, equaliser, Dolby, dbx, auto volume, night, lip-sync, output format | Opens a page | Our sound centre shows the current state where Android exposes it and opens the TV's sound settings for the rest. An equaliser over every app is officially unsupported on Android; assume it will not reach TV speakers or HDMI sound. |
| Picture modes, brightness, game mode | Opens a page | Same as sound. |
| Wi-Fi, Bluetooth pairing, accessibility, date and time, apps, about, energy modes | Opens a page | Settings hub links. |
| Game info (resolution, refresh rate, HDR, VRR, ALLM) | Not reachable | No public way to read the HDMI signal. Our game bar shows what we know (input, PS5 on or off) and links to picture and sound. |
| Crosshair or overlay over the PS5 | Maybe | Our Home-button service might draw over HDMI video. Unconfirmed; test on the TV before designing it in detail. |
| Haier's own Gaming Bar | Not reachable (Haier's app) | We can try to open it from our game bar. |
| HDMI-CEC (wake the PS5, its name) | Not reachable | Switching to HDMI 1 still wakes the PS5 when HDMI-CEC is on in Haier's settings. |
| Continue watching, watchlist, Google's content rows | Not reachable | Other apps' rows are private to Google. Fits the "no suggested shows" rule anyway. |
| Google profiles, kids profiles | Not reachable | One user: Philip. |
| Google Home panel (cameras, lights) | Not reachable | Long-press Home opens it today; note it when the Home button is redirected. |
| Chromecast, Spotify Connect, YouTube and Netflix from the phone | Built in, works by itself | Our "Send to TV" screen explains and shows ready; the apps take over when something arrives. |
| AirPlay | Through the AirPlay receiver app | Our button opens it. |
| Gemini | Not on this TV | Google requires 2 GB memory; this TV has 1.8 GB, so it stays on Google Assistant. |

Google TV itself, for reference: its newest home (rolling out since autumn 2025) has Home, Live and Apps tabs. Search, screensaver and Quick Settings are icons in the top bar, and Watchlist and Library sit in the profile menu. Quick Settings holds the account, a settings gear, Screensaver, Wi-Fi, Accessibility, Bluetooth, sound output, the TV maker's tiles (inputs, picture) and a notifications feed. Google's screensaver shows Google Photos, Art gallery, clock and weather; on this TV it gets only the basic photo slideshow, because the moving one needs 2 GB.

## Open points

- Weather needs Philip's city.
- Which remote key opens the game bar, and whether the TV lets our app see it first.
- Test on the TV (read-only first, with Philip's OK): an overlay over HDMI video, a live HDMI preview inside our screen, the names of Haier's sound and picture pages.
- Apple TV, iQIYI and TCL Browser: keep in All apps or hide.
