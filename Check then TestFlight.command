#!/usr/bin/env bash
# Double-click: install ONO on your plugged-in iPhone so you can look at it,
# then upload to TestFlight only if you say it looks right.
source "$(dirname "$0")/scripts/common.sh"
source "$(dirname "$0")/scripts/ios.sh"

need_xcode
maybe_upgrade_flutter

say "Looking for your iPhone…"
DEVICE=$(connected_iphone)
if [ -z "$DEVICE" ]; then
  cat <<'TXT'
No iPhone found. Do these, then press Enter:
  1. Plug the iPhone into the Mac with a cable and unlock it.
  2. Tap "Trust This Computer" on the iPhone if asked, and enter your passcode.
  3. iPhone: Settings → Privacy & Security → Developer Mode → On (the phone restarts).
TXT
  read -r -p "Press Enter when ready… " _
  DEVICE=$(connected_iphone)
  [ -n "$DEVICE" ] || fail "Still no iPhone. Open Xcode → Window → Devices and Simulators; the phone must appear there without warnings."
fi
echo "iPhone: $DEVICE"

ask_capabilities_once

say "Step 1 of 2: installing ONO on your iPhone (5–10 minutes)…"
run_logged build/ios-install.log flutter run --release -d "$DEVICE" -t lib/main_production.dart --no-resident \
  || install_built_app "$DEVICE" \
  || fail "Installing on the iPhone failed. Send me the error lines above (or try \"Install on my iPhone\", which explains signing)."

cat <<'TXT'

ONO is on your iPhone, signed in to the same account as before.
Open it and look at Today and Me. Take screenshots (side button + volume up).
If it says "Untrusted Developer": Settings → General → VPN & Device
Management → your Apple ID → Trust.

TXT
read -r -p "Step 2 of 2: does it look right? Upload to TestFlight now? [y/N] " OK
case "$OK" in
  y|Y|yes|Yes)
    ONO_WHICH=1 exec "$(dirname "$0")/ONO to TestFlight.command" ;;
  *)
    echo "Not uploaded. Tell me what looks wrong and I'll fix it."
    read -r -p "Press Enter to close…" _ ;;
esac
