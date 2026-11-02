# TV backup and restore

Two scripts for an Android / Google TV, written for a Haier H50S80EUX. They work over ADB from
a laptop on the same network as the TV. Run the backup **before** any debloat (TV Detox or by hand).

## 1. Back up

```sh
sh backup.sh <TV_IP>              # or <TV_IP>:<port> if you paired with Wireless debugging
APKS=1 sh backup.sh <TV_IP>       # also copy the apps you installed yourself
```

It changes nothing on the TV. It creates `backups/<model>-<date>/` containing:

- every app, and which ones are on, off, or removed for your user
- all `global`, `secure` and `system` settings
- the home screen, keyboard, accessibility services and notification access
- which app handles each remote button, your saved Wi-Fi networks and which app owns them
- a screenshot of the home screen, and a `SHA256SUMS` file to detect damage

**Check the backup works:** run `sh restore.sh <TV_IP> backups/<folder>` straight away. It should say
*"Nothing to restore: the TV already matches the backup."* Then copy the folder off the laptop too.

## 2. Restore

```sh
sh restore.sh <TV_IP> backups/<folder>              # apps, home screen, keyboard, accessibility
sh restore.sh <TV_IP> backups/<folder> --settings   # also every other setting that changed
```

It shows the plan and asks first. It only turns things back **on**, never off. Apps installed
since the backup, or apps that were off in the backup and are on now, are listed but not changed.
Restart the TV afterwards.

## What no backup can save (without root)

- **The firmware itself:** the debloat never touches it, so a factory reset always brings it back.
- **App data:** logins and watch history. You sign in again.
- **Wi-Fi passwords:** have yours at hand.

## If the TV is stuck restarting

The laptop can often connect for a few seconds during each boot:

```sh
YES=1 sh restore.sh <TV_IP> backups/<folder>
```

It waits for the TV and doesn't ask. If even that fails, this turns every disabled app back on:

```sh
adb connect <TV_IP>:5555 && adb wait-for-device
for p in $(adb shell pm list packages -d | tr -d '\r' | sed 's/package://'); do adb shell pm enable "$p"; done
```

**Last resort:** a factory reset from the TV's recovery menu. That wipes your apps and settings,
but returns the TV to how it left the factory. Find how to open recovery on your model in
Haier's manual or support pages **before** you start, while the TV still works.

## Requirements

`adb` (Mac: `brew install android-platform-tools`; Windows: Google's SDK Platform-Tools, and run
the scripts from Git Bash). Turn off USB / network / wireless debugging on the TV when done.
