#!/bin/sh
# Puts a TV back the way backup.sh saved it. Shows the plan and asks before changing anything.
#
#   sh restore.sh <TV_IP> backups/<folder>              apps, home screen, keyboard, accessibility
#   sh restore.sh <TV_IP> backups/<folder> --settings   also every other setting that changed
#   YES=1 sh restore.sh ...                             don't ask (for when the TV keeps restarting)
#
# It only turns things back ON. It never turns an app off: that's the risky direction, and an
# app that was on in the backup and is on now needs nothing. Apps that were off in the backup
# but are on now are listed, and left on.
set -e
export MSYS_NO_PATHCONV=1
export LC_ALL=C   # same sort order as backup.sh, so the lists compare correctly

TARGET="$1"; DIR="$2"; SETTINGS=
[ "$3" = "--settings" ] && SETTINGS=1
[ -n "$TARGET" ] && [ -n "$DIR" ] || { echo "Usage: sh restore.sh <TV_IP>[:port] <backup folder> [--settings]" >&2; exit 1; }
for f in packages.txt packages-disabled.txt packages-incl-uninstalled.txt settings-secure.txt home-activity.txt; do
  [ -s "$DIR/$f" ] || { echo "$DIR/$f is missing or empty. Is that a folder made by backup.sh?" >&2; exit 1; }
done

# Refuse a damaged or edited backup, unless you say so.
if [ -f "$DIR/SHA256SUMS" ]; then
  if command -v sha256sum >/dev/null 2>&1; then chk="sha256sum -c --quiet"; else chk="shasum -a 256 -c --quiet"; fi
  if ! ( cd "$DIR" && $chk SHA256SUMS >/dev/null 2>&1 ); then
    echo "The backup's files don't match their checksums: it was changed or damaged." >&2
    [ "$FORCE" = 1 ] || { echo "Run with FORCE=1 to use it anyway." >&2; exit 1; }
  fi
fi

command -v adb >/dev/null 2>&1 || { echo "adb is missing." >&2; exit 1; }
case "$TARGET" in
  *.*.*.*:*) TV=$TARGET ;;
  *.*.*.*)   TV=$TARGET:5555 ;;
  *)         TV=$TARGET ;;
esac
case "$TV" in *:*) adb connect "$TV" >/dev/null 2>&1 || true ;; esac
# A TV stuck restarting is only reachable for a few seconds per boot, so wait for it.
echo "Waiting for $TV…"
adb -s "$TV" wait-for-device
[ "$(adb -s "$TV" get-state 2>/dev/null)" = device ] || { echo "Can't reach $TV." >&2; exit 1; }

tv() { adb -s "$TV" shell "$@" </dev/null | tr -d '\r'; }
# Quotes a value for the TV's shell: adb joins arguments into one command line there.
q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
pkgs() { tv pm list packages "$@" | sed -n 's/^package://p' | sort -u; }

tmp=$(mktemp -d 2>/dev/null || mktemp -d -t tvrestore)
trap 'rm -rf "$tmp"' EXIT
pkgs > "$tmp/now"; pkgs -d > "$tmp/now-off"; pkgs -u > "$tmp/now-all"
[ -s "$tmp/now" ] || { echo "Couldn't read the TV's app list. Nothing was changed." >&2; exit 1; }

# Off now, but not off in the backup, and still on the TV: turn back on.
comm -23 "$tmp/now-off" "$DIR/packages-disabled.txt" > "$tmp/enable"
# In the backup, missing now, but its files are still on the TV (removed for this user only).
comm -23 "$DIR/packages.txt" "$tmp/now" | comm -12 - "$tmp/now-all" > "$tmp/reinstall"
# In the backup, and gone from the TV entirely: only the APK copy or Google Play can bring it back.
comm -23 "$DIR/packages.txt" "$tmp/now-all" > "$tmp/gone"
# For information only.
comm -12 "$DIR/packages-disabled.txt" "$tmp/now" | comm -23 - "$tmp/now-off" > "$tmp/were-off-now-on"
comm -13 "$DIR/packages.txt" "$tmp/now" > "$tmp/new"

# Settings: the few the debloat touches, or all of them with --settings.
setting_of() { sed -n "s/^$2=//p" "$1" | head -1; }
KEYS="secure:default_input_method secure:enabled_input_methods secure:enabled_accessibility_services
secure:accessibility_enabled secure:enabled_notification_listeners"
: > "$tmp/settings"   # lines: namespace<TAB>key<TAB>value ("<delete>" removes the key)
add_setting_diff() {  # namespace key
  ns=$1; key=$2; f="$DIR/settings-$ns.txt"
  [ -f "$f" ] || return 0
  now=$(tv settings get "$ns" "$key")
  if grep -q "^$key=" "$f"; then want=$(setting_of "$f" "$key"); else want=null; fi
  [ "$now" = "$want" ] && return 0
  [ "$want" = null ] && want="<delete>"
  printf '%s\t%s\t%s\n' "$ns" "$key" "$want" >> "$tmp/settings"
}
for k in $KEYS; do add_setting_diff "${k%%:*}" "${k#*:}"; done
if [ -n "$SETTINGS" ]; then
  for ns in global secure system; do
    [ -f "$DIR/settings-$ns.txt" ] || continue
    tv settings list "$ns" > "$tmp/now-$ns"
    # Every key whose value changed or disappeared. New keys are left alone.
    # Only key=value lines: the rare multi-line value would otherwise look like a key of its own.
    awk -F= -v ns="$ns" '!/^[A-Za-z0-9_.:-]+=/ { next }
         NR==FNR { k=$1; sub(/^[^=]*=/, ""); now[k]=$0; seen[k]=1; next }
         { k=$1; v=$0; sub(/^[^=]*=/, "", v); if (!(k in seen) || now[k] != v) print ns "\t" k "\t" v }' \
      "$tmp/now-$ns" "$DIR/settings-$ns.txt" >> "$tmp/settings"
  done
  sort -u "$tmp/settings" -o "$tmp/settings"
fi

want_home=$(tail -1 "$DIR/home-activity.txt")
now_home=$(tv cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME | tail -1)
case "$want_home" in */*) ;; *) want_home= ;; esac

n() { grep -c . "$1" || true; }
echo
echo "== Plan"
echo "Turn back on: $(n "$tmp/enable") app(s)";        sed 's/^/  /' "$tmp/enable"
echo "Reinstall from the TV's own copy: $(n "$tmp/reinstall") app(s)"; sed 's/^/  /' "$tmp/reinstall"
if [ -n "$want_home" ] && [ "$want_home" != "$now_home" ]; then
  echo "Home screen: $now_home -> $want_home"
else
  echo "Home screen: already $now_home"
fi
echo "Settings to put back: $(n "$tmp/settings")"
awk -F'\t' '{ v=$3; if (length(v) > 70) v=substr(v,1,70) "…"; print "  " $1 " " $2 " = " v }' "$tmp/settings"
echo
echo "== Not changed (for your information)"
if [ -s "$tmp/gone" ]; then
  echo "Gone from the TV completely. Reinstall from Google Play$( [ -d "$DIR/apks" ] && echo ' or from the apks folder (see below)'):"
  sed 's/^/  /' "$tmp/gone"
fi
if [ -s "$tmp/were-off-now-on" ]; then echo "Were off in the backup, on now (left on):"; sed 's/^/  /' "$tmp/were-off-now-on"; fi
if [ -s "$tmp/new" ]; then echo "Installed since the backup (left installed, remove with: adb uninstall <app>):"; sed 's/^/  /' "$tmp/new"; fi

if [ ! -s "$tmp/enable" ] && [ ! -s "$tmp/reinstall" ] && [ ! -s "$tmp/settings" ] \
   && { [ -z "$want_home" ] || [ "$want_home" = "$now_home" ]; }; then
  echo; echo "Nothing to restore: the TV already matches the backup."; exit 0
fi

echo
answer=${YES:+y}
if [ -z "$answer" ]; then
  printf "Go ahead? [y/N] "; read answer </dev/tty || answer=n
fi
case "$answer" in y|Y|yes) ;; *) echo "Nothing was changed."; exit 0 ;; esac

problems=0
echo
for p in $(cat "$tmp/enable"); do
  tv pm enable "$p" >/dev/null 2>&1 || true
  if tv pm list packages -d "$p" | grep -Fqx "package:$p"; then echo "  FAILED to turn on $p" >&2; problems=$((problems+1)); else echo "  on   $p"; fi
done
for p in $(cat "$tmp/reinstall"); do
  tv cmd package install-existing --user 0 "$p" >/dev/null 2>&1 || true
  if tv pm list packages "$p" | grep -Fqx "package:$p"; then echo "  back $p"; else echo "  FAILED to reinstall $p" >&2; problems=$((problems+1)); fi
done
if [ -s "$tmp/enable" ] || [ -s "$tmp/reinstall" ]; then
  # Android writes the app on/off list to disk a few seconds later. A restart before then can lose it.
  echo "Letting the TV save that (15 seconds)…"; sleep 15
fi

# Google TV's home screen can come back without the notification access it needs.
LX=com.google.android.apps.tv.launcherx
if grep -Fqx "$LX" "$tmp/enable" "$tmp/reinstall" 2>/dev/null; then
  tv cmd notification allow_listener "$LX/.coreservices.notificationlistener.TvNotificationListenerService" >/dev/null 2>&1 || true
fi

if [ -n "$want_home" ] && [ "$want_home" != "$now_home" ]; then
  tv cmd role add-role-holder --user 0 android.app.role.HOME "${want_home%%/*}" >/dev/null 2>&1 || true
  tv cmd package set-home-activity "$want_home" >/dev/null 2>&1 || true
  got=$(tv cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME | tail -1)
  if [ "$got" = "$want_home" ]; then echo "  home $want_home"
  else echo "  Home still opens $got, not $want_home. If another home app is installed, remove it (TV Detox: sh undo.sh <TV_IP>)." >&2; problems=$((problems+1)); fi
fi

# Keyboard settings go through ime too, so the system actually switches.
kb=$(awk -F'\t' '$1=="secure" && $2=="default_input_method" {print $3}' "$tmp/settings")
if [ -n "$kb" ] && [ "$kb" != "<delete>" ]; then
  tv ime enable "$kb" >/dev/null 2>&1 || true
  tv ime set "$kb" >/dev/null 2>&1 || true
fi
while IFS="$(printf '\t')" read -r ns key val; do
  [ -n "$key" ] || continue
  if [ "$val" = "<delete>" ]; then tv "settings delete $ns $key" >/dev/null 2>&1 || true
  else tv "settings put $ns $key $(q "$val")" >/dev/null 2>&1 || true; fi
  now=$(tv settings get "$ns" "$key")
  if [ "$val" = "<delete>" ] && [ "$now" = null ] || [ "$now" = "$val" ]; then echo "  set  $ns $key"
  else echo "  FAILED $ns $key (the system may protect it)" >&2; problems=$((problems+1)); fi
done < "$tmp/settings"

if [ -s "$tmp/gone" ] && [ -d "$DIR/apks" ]; then
  echo
  echo "To reinstall an app that's gone, from its saved copy:"
  echo "  adb -s $TV install-multiple $DIR/apks/<app>/*.apk"
fi

echo
if [ "$problems" -gt 0 ]; then
  echo "$problems thing(s) couldn't be restored (see above). Restart the TV and run this again."
  exit 1
fi
echo "Restored. Restart the TV once to check it starts normally: adb -s $TV reboot"
