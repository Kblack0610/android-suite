#!/usr/bin/env bash
# wall-panel-provision.sh - ONE command to turn a Headwind-enrolled Lenovo tablet
# into a finished FreeKiosk Home Assistant wall panel.
#
# Chains the whole flow that was done by hand for the first two tablets:
#   detect -> debloat(aggressive) -> FreeKiosk install+config -> OS kiosk tuning
#   -> runtime grants -> set-as-home -> disable lock screen -> wireless ADB.
#
# One-time HUMAN prereqs (ADB can't bootstrap these):
#   1. Headwind device-owner enrolled: factory reset -> tap 6-7x on the FIRST
#      setup screen -> scan the Headwind QR -> SKIP the Google account.
#   2. Developer options -> USB debugging ON; plug in USB; tap "Allow" (RSA).
#
# Still manual AFTER (printed at the end):
#   - HA login once in FreeKiosk (session persists via keep-me-logged-in).
#   - Wireless Debugging pairing for reboot-proof ADB (needs the on-screen code).
#
# Usage:
#   wall-panel-provision.sh --serial SERIAL --name wall-<room> [--device m11|m9]
#                           [--url URL] [--pin PIN] [--dry-run]
set -euo pipefail

SUITE="$HOME/.dotfiles/.local/src/android-suite"
FK_PROVISION="$HOME/dev/home/home-config/scripts/home-assistant/provision-wall-tablet.sh"
FK_APK="$SUITE/apks/freekiosk.apk"

SERIAL="" NAME="" DEVICE="m11" DRY=0
URL="https://hass.kblab.me/wall-panels/home?kiosk"
PIN="4321"

die() { echo "error: $*" >&2; exit 1; }
while [ $# -gt 0 ]; do
  case "$1" in
    --serial|-S) SERIAL="$2"; shift 2;;
    --name) NAME="$2"; shift 2;;
    --device|-D) DEVICE="$2"; shift 2;;
    --url) URL="$2"; shift 2;;
    --pin) PIN="$2"; shift 2;;
    --dry-run) DRY=1; shift;;
    -h|--help) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    *) die "unknown arg: $1";;
  esac
done
[ -n "$SERIAL" ] || die "--serial is required (multiple adb devices/emulators may be attached)"
[ -n "$NAME" ]   || die "--name is required (e.g. wall-kitchen)"
[ -f "$FK_APK" ] || die "FreeKiosk APK missing at $FK_APK (curl the release from github.com/RushB-fr/freekiosk)"
command -v adb >/dev/null || die "adb not found"

# FreeKiosk's REST key is SET-ONCE (no ADB intent or endpoint changes it later), so every
# panel gets the one shared key held in rbw; a lost key would lock out /api/js and /api/url.
REST_KEY_FOLDER="wall-tablets" REST_KEY_ENTRY="freekiosk-rest-key"
REST_KEY_REF="rbw $REST_KEY_FOLDER/$REST_KEY_ENTRY"
command -v rbw >/dev/null || die "rbw not found: the REST key comes from $REST_KEY_REF"
REST_KEY="$(rbw get --folder "$REST_KEY_FOLDER" "$REST_KEY_ENTRY" </dev/null 2>/dev/null | head -n 1)" || true
[ -n "$REST_KEY" ] || die "no REST key from $REST_KEY_REF (rbw locked, or the entry is missing); run 'rbw unlock' and retry"

A() { if [ "$DRY" = 1 ]; then echo "  adb -s $SERIAL $*"; else adb -s "$SERIAL" "$@"; fi; }
step() { echo; echo "==> $*"; }

MODEL="$(adb -s "$SERIAL" shell getprop ro.product.model 2>/dev/null | tr -d '\r' || echo '?')"
OWNER="$(adb -s "$SERIAL" shell dpm list-owners 2>/dev/null | tr -d '\r' | grep -c hmdm || true)"
echo "==> Wall-panel provision: $NAME  ($MODEL, serial $SERIAL, profile $DEVICE)"
[ "$OWNER" -ge 1 ] 2>/dev/null || echo "    WARNING: Headwind device-owner not detected - enroll via QR first (see --help)."

step "1/7 Debloat (aggressive)"
# Exit 2 is a package pm refused: the panel still gets the rest, and this run exits 2 at the end.
DEBLOAT_RC=0
( cd "$SUITE" && ./provision.sh debloat --level aggressive -S "$SERIAL" --force $([ "$DRY" = 1 ] && echo --dry-run) ) || DEBLOAT_RC=$?
[ "$DEBLOAT_RC" -eq 0 ] || [ "$DEBLOAT_RC" -eq 2 ] || exit "$DEBLOAT_RC"
[ "$DEBLOAT_RC" -eq 0 ] || echo "    WARNING: some packages failed to debloat (see above); continuing"

step "2/7 FreeKiosk install + config (URL/PIN/kiosk/auto-boot/REST)"
"$FK_PROVISION" --serial "$SERIAL" --name "$NAME" --apk "$FK_APK" \
  --url "$URL" --pin "$PIN" --rest-key "$REST_KEY" $([ "$DRY" = 1 ] && echo --dry-run)

step "3/7 OS kiosk tuning (profile $DEVICE)"
( cd "$SUITE" && ./provision.sh config --device "$DEVICE" -S "$SERIAL" --force $([ "$DRY" = 1 ] && echo --dry-run) )

step "4/7 Runtime grants (prevents the first-boot permission dialog)"
for p in POST_NOTIFICATIONS CAMERA ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION; do
  A shell pm grant com.freekiosk "android.permission.$p" || true
done
A shell appops set com.freekiosk SYSTEM_ALERT_WINDOW allow || true

step "5/7 Set FreeKiosk as home launcher"
A shell cmd package set-home-activity com.freekiosk/.MainActivity || true

step "6/7 Disable lock screen (wall panel never locks)"
A shell locksettings set-disabled true || true

step "7/7 Flip to wireless ADB (unplug after this)"
if [ "$DRY" = 1 ]; then echo "  adb -s $SERIAL tcpip 5555 ; adb connect <ip>:5555"; else
  IP="$(adb -s "$SERIAL" shell ip route 2>/dev/null | awk '/wlan0/ {print $9; exit}' | tr -d '\r')"
  adb -s "$SERIAL" tcpip 5555 >/dev/null 2>&1 || true; sleep 2
  [ -n "$IP" ] && adb connect "$IP:5555" 2>&1 | tail -1
  echo "  wireless serial: ${IP:-<unknown>}:5555"
fi

cat <<EOF

==> Scripted provisioning done for '$NAME' ($MODEL).
    REST key: from $REST_KEY_REF
    Control channel: curl -H "X-Api-Key: \$(rbw get --folder $REST_KEY_FOLDER $REST_KEY_ENTRY)" http://<ip>:8080/api/status
                     POST /api/js {"code":"..."} + /api/url {"url":"..."} (PIN=$PIN)

Finish ON THE TABLET (not ADB-scriptable):
  1. HA login: log in once in FreeKiosk (keep-me-logged-in persists it).
  2. Wireless Debugging (reboot-proof ADB): Settings > Developer options >
     Wireless debugging > "Pair device with pairing code" -> run:
       adb pair <ip>:<pair-port> <6-digit-code>
     (the tcpip:5555 link above works now but DROPS ON REBOOT - persist.adb.tcp.port
     is empty; without this pairing a reboot needs USB to get wireless adb back.)
  3. Change the PIN from '$PIN' if you want (FreeKiosk settings, or --pin next time).
  4. VOICE (Binks satellite): assign the browser in HA's Voice Satellite panel, then
     verify the mic. getUserMedia FAIL modes: NotAllowedError = permission (rare,
     FreeKiosk auto-grants once RECORD_AUDIO exists); NotReadableError "could not
     start audio source" = the mic source won't open - reboot to clear a stuck audio
     HAL, and test the mic natively (com.zui.recorder) to rule out hardware.

Headwind manages it OTA from here (fleet: android_<device> in gatus).
EOF
if [ "$DEBLOAT_RC" -ne 0 ]; then
  echo "Debloat left packages installed (step 1): exit 2"
  exit 2
fi
