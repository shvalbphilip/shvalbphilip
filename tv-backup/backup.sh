#!/bin/sh
# Saves everything a debloat can change on an Android / Google TV, so restore.sh can put it back.
# Read-only: it changes nothing on the TV.
#
#   sh backup.sh <TV_IP>             e.g. sh backup.sh 192.168.1.50   (port 5555 is added)
#   sh backup.sh <TV_IP>:<port>      when you connected with Wireless debugging
#   APKS=1 sh backup.sh <TV_IP>      also copy the apps you installed yourself (can be large)
#
# What it can't save, because Android doesn't allow it without root: the firmware itself,
# app data (logins, watch history), and Wi-Fi passwords. A factory reset always brings the
# firmware's own apps back, so nothing here is the only way back.
set -e
# Git Bash on Windows rewrites arguments that start with / into Windows paths. Stop it.
export MSYS_NO_PATHCONV=1
export LC_ALL=C   # fixed sort order, so restore.sh can compare lists

TARGET="$1"
[ -n "$TARGET" ] || { echo "Usage: sh backup.sh <TV_IP>[:port]" >&2; exit 1; }
command -v adb >/dev/null 2>&1 || { echo "adb is missing. Mac: brew install android-platform-tools. Windows: https://developer.android.com/tools/releases/platform-tools" >&2; exit 1; }

case "$TARGET" in
  *.*.*.*:*) TV=$TARGET ;;
  *.*.*.*)   TV=$TARGET:5555 ;;
  *)         TV=$TARGET ;;          # an adb serial, used as is
esac
case "$TV" in *:*) adb connect "$TV" >/dev/null 2>&1 || true ;; esac
state=$(adb -s "$TV" get-state 2>&1 || true)
case "$state" in
  device) ;;
  *unauthorized*) echo "The TV is asking \"Allow debugging?\". Press Allow (tick \"Always allow\"), then run this again." >&2; exit 1 ;;
  *) echo "Can't reach $TV. Is the TV on, on this network, with debugging turned on?" >&2; exit 1 ;;
esac

# Runs a command on the TV; strips Windows-style line endings adb adds on some hosts.
tv() { adb -s "$TV" shell "$@" </dev/null | tr -d '\r'; }

model=$(tv getprop ro.product.model | tr -c 'A-Za-z0-9._-' '_' | sed 's/_*$//')
DIR="backups/${model:-tv}-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$DIR"
echo "Backing up $TV into $DIR"

# save <file> <command...>: one file per command, so a failure names exactly what's missing.
failed=""
save() {
  f="$1"; shift
  if tv "$@" > "$DIR/$f" 2>/dev/null && [ -s "$DIR/$f" ]; then
    echo "  saved $f"
  else
    echo "  could not save $f" >&2; failed="$failed $f"
  fi
}
# Sorted package names only; "package:" prefixes stripped so files diff cleanly.
save_pkgs() {
  f="$1"; shift
  if out=$(tv pm list packages "$@" 2>/dev/null); then
    printf '%s\n' "$out" | sed -n 's/^package://p' | sort -u > "$DIR/$f"
    echo "  saved $f ($(grep -c . "$DIR/$f" || true) apps)"
  else
    : > "$DIR/$f"; echo "  could not save $f" >&2; failed="$failed $f"
  fi
}

echo "Device"
save device-props.txt getprop
save meminfo.txt cat /proc/meminfo

echo "Apps"
save_pkgs packages.txt                 # installed for this user (what you see)
save_pkgs packages-disabled.txt -d     # already off (some ship off from the factory)
save_pkgs packages-system.txt -s
save_pkgs packages-user-installed.txt -3
save_pkgs packages-incl-uninstalled.txt -u   # also lists apps removed only for this user
save packages-paths.txt pm list packages -f
save dumpsys-package.txt dumpsys package     # full detail: versions, flags, components

echo "Settings"
save settings-global.txt settings list global
save settings-secure.txt settings list secure   # keyboard, accessibility services, etc.
save settings-system.txt settings list system
save device-config.txt device_config list

echo "Home screen, keyboard, remote"
save home-activity.txt cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME
save home-candidates.txt cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME
save role-home.txt cmd role get-role-holders --user 0 android.app.role.HOME
save keyboards.txt ime list -s
save notification-listeners.txt cmd notification list_listeners
save remote-keys.txt dumpsys window policy          # which app each remote button goes to

echo "Network"
save wifi-networks.txt cmd wifi list-networks
# Which app "owns" each saved network. Turning that app off makes Android erase the network.
save wifi-owners.txt "dumpsys wifi | grep -o 'cname=[^ ]*' | sort -u"
save ip.txt ip addr show

# A picture of the current home screen, for reference.
adb -s "$TV" shell input keyevent KEYCODE_HOME >/dev/null 2>&1 || true
sleep 2
if adb -s "$TV" exec-out screencap -p > "$DIR/home-screen.png" 2>/dev/null && [ -s "$DIR/home-screen.png" ]; then
  echo "  saved home-screen.png"
else
  rm -f "$DIR/home-screen.png"; echo "  no screenshot (not needed for restore)"
fi

if [ "$APKS" = 1 ]; then
  echo "Your installed apps (APK files)"
  mkdir -p "$DIR/apks"
  for p in $(cat "$DIR/packages-user-installed.txt"); do
    mkdir -p "$DIR/apks/$p"
    # An app can be split into several APK files; keep them all together.
    for path in $(tv pm path "$p" | sed -n 's/^package://p'); do
      adb -s "$TV" pull "$path" "$DIR/apks/$p/" >/dev/null 2>&1 || { echo "  could not copy $p" >&2; failed="$failed apks/$p"; }
    done
    echo "  copied $p"
  done
fi

# Restore can't work without these. Anything else missing is only a warning.
for f in packages.txt packages-disabled.txt packages-incl-uninstalled.txt settings-secure.txt home-activity.txt; do
  case " $failed " in *" $f "*) echo "FAILED: $f is missing, so this backup is NOT usable for restore. Run it again." >&2; exit 1 ;; esac
done

# A checksum list so you can tell later that the backup wasn't changed or damaged.
( cd "$DIR" && find . -type f ! -name SHA256SUMS | sort | while read -r f; do
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$f"; else shasum -a 256 "$f"; fi
  done > SHA256SUMS )

{
  echo "Backup of $TV taken $(date)"
  echo "Model: $(tv getprop ro.product.model)  Brand: $(tv getprop ro.product.brand)"
  echo "Android $(tv getprop ro.build.version.release) (SDK $(tv getprop ro.build.version.sdk)), build $(tv getprop ro.build.display.id)"
  echo "Home screen at backup time: $(tail -1 "$DIR/home-activity.txt")"
  echo "Apps off at backup time: $(grep -c . "$DIR/packages-disabled.txt" || true)"
  [ -z "$failed" ] || echo "Not saved (not needed for restore):$failed"
} > "$DIR/SUMMARY.txt"

echo
cat "$DIR/SUMMARY.txt"
echo
echo "Done. Keep this folder somewhere safe (a USB stick or cloud drive too)."
echo "To go back later: sh restore.sh <TV_IP> $DIR"
