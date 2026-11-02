# Philip's Room TV — handoff

The full context so a new Claude session (desktop app or CLI on Philip's Mac) can continue without the original chat. Read this file first, then `design-system/README.md`.

## Goal

Make the Haier TV in Philip's room his own: remove the junk and ads, put a custom home screen on top of Google TV, map the remote's buttons, and mirror the Mac to the TV. Nothing irreversible, no root.

## The TV (confirmed by the read-only backup)

- Haier H50S80EUX, 50" QLED. Firmware "Haier MatrixTV DE", Android 14 (SDK 34), build `UKN5.251016.114`, about 1.8 GB RAM, MediaTek inside.
- Home screen today: Google TV (`com.google.android.apps.tv.launcherx/.home.HomeActivity`).
- Apps that also answer the Home button: TV Settings, **Cellcom TV** (`com.cellcom.cellcom_tv`), Google TV, the setup app (`setupwraith`) and `com.telink.lt`. So turning Google's home off could hand Home to Cellcom TV or the setup app.
- Wi-Fi is saved by the system (`android.uid.system:1000`), not the setup app, so the Wi-Fi-erase trap does not apply.
- Connection: **Wireless debugging only** (pairing code, then connect). The connect port changes after every TV restart: read it from the TV's Wireless debugging screen.
- Haier's `it.hon.service` and `com.haierubic.usmartdevice` are always running (PERSISTENT) on this firmware: leave them.
- HDMI and Live TV go through `com.mediatek.tv.oneworld.tvcenter`. The TV Detox script marks it "review", but it must **never** be turned off.

## Backup (done, verified)

- `../tv-backup/backup.sh` and `restore.sh` (read their README). A backup was taken on the Mac at `~/shvalbphilip/tv-backup/backups/Haier_MatrixTV_DE-20261102-220419/`, and `restore.sh` against it reported "Nothing to restore". It is git-ignored on purpose: it holds network details. Keep a second copy off the Mac.
- `restore.sh` only turns things back on; it never turns anything off.

## Decisions made with Philip

1. **Our home screen sits on top of Google's.** Google's home stays installed, because Philip wants **voice search and casting**, and because of the Cellcom TV issue above. Home opens our screen through an accessibility "Home button" service (the approach TV Detox uses).
2. **Look:** dark, minimal, luxurious, built on how tvOS works (Top Shelf, layered tiles, one clear focus). It's specified in `design-system/` and shown in `mockup/home-v2.html`.
3. **Dock (9 apps, matching the remote's 1–9 keys):** Netflix, YouTube, Disney+, Prime Video, Max, Spotify, 12+, 13, Kan Box. Kan Box is probably `com.applicaster.il.ch1`: confirm on the TV.
4. **Actions row:** PlayStation (HDMI 1), Mirror Mac, Voice, Play Store, Inputs, Settings.
5. **Remote map** (see the table in `design-system/README.md`): red is PlayStation, green is Mirror Mac, yellow is Play Store, blue is free, and the YouTube Music button opens Spotify. Every remap must first be tested: run `adb shell dumpsys window policy` and check `remote-keys.txt` in the backup to see which keys Haier's software grabs first (`com.haier.tv.hmagicboard`, `com.mediatek.android.tv.haiertvglobalkeyoverlay`).
6. **Mac mirroring:** AirMirror is already installed (`com.boost.airplay.receiver`; reviews say the free version stops after about 15 minutes). Chrome → Cast → Cast screen works through Google Cast. Keep `com.google.android.apps.mediashell`, the AirMirror app and `com.mediatek.miracast`.

## Cleanup plan (not run yet; one batch at a time with a restart after each, with Philip's OK)

- **Batch 1:** `com.mediatek.tv.retaildemo`, `com.haier.tvhousekeeper`, `com.haier.emanual9603`, `com.haier.apps`, `com.google.android.feedback`, `com.google.android.play.games`, `com.android.printspooler`, `com.android.htmlviewer`.
  - YouTube Music is **not** on this list: the remote has a YouTube Music button.
- **Batch 2:** `tv.anoki.acr.anokiacroptin` (probably ACR viewing tracking; inferred from the name), `com.haier.oemtabprovider`, `com.mediatek.tv.launcher.partner` (likely the sponsored rows; inferred from the name).
- **Never turn off:**
  - `com.mediatek.tv.oneworld.tvcenter`, `com.mediatek.tv.settings`, `com.mediatek.dtv.tvinput.dvbtuner`, `com.google.android.tv.inputplayer`
  - `com.haier.tv.hmagicboard`, `com.haier.hkcfac`, `com.haier.appmanager.dispatcher`, `com.haier.bt_pair_tips`, `com.telink.lt`
  - `com.mediatek.tv.systemupdater`, Gboard
  - Google's home (`launcherx`) and the setup app (`setupwraith`)
  - `katniss` (voice), `mediashell` (cast)
  - anything the candidates list marks "never", and anything still marked "review" that isn't named above

## Next steps

1. **Weather:** ask Philip's city. Pick a free, key-less weather source and confirm its terms.
2. **Build the launcher:** start from Ansub/tv-detox at commit `b22a1e3` (MIT; plain Java, no Gradle; reviewed). Restyle it to `design-system/` and add:
   - the Top Shelf
   - layered tiles with tile numbers
   - the actions row (HDMI 1 via TvContract passthrough input; open the AirPlay receiver)
   - the weather pill
   - key mapping in the accessibility service
   - Bricolage Grotesque and Manrope bundled (both open-licence)
   - app hue taken from each app's banner (AndroidX Palette, or a small hand-written equivalent if staying library-free)
3. **Check the screen size:** run `adb shell wm size` and `adb shell wm density` and convert canvas pixels to dp.
4. **Install** the launcher (keep Google's home), turn on the Home button service, and test each remote key one by one.
5. **Clean up,** batch by batch, as above.
6. **Close up:** turn Wireless debugging off and remove the paired Mac from the TV's paired devices.

## Links (private to Philip's claude.ai account)

- Mockup v2: https://claude.ai/artifact/NXTDKd5GKqo257VMHvckHy
- Design system: https://claude.ai/artifact/66Vqwta9YoX9mn2xNzmXF6

## Safety rules for any session

- Read-only first; ask before every change; disable, never uninstall; keep an undo list.
- No `GOOGLE_TV=1` replacement of Google's home, no root, no fastboot, no factory reset unless Philip asks.
- Only on Philip's home network. Afterwards, turn debugging off.
