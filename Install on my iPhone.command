#!/usr/bin/env bash
# Double-click to install ONO on your iPhone so you can use it for days
# without the Mac. Needs Xcode and a USB cable (or Wi-Fi pairing).
source "$(dirname "$0")/scripts/common.sh"
source "$(dirname "$0")/scripts/ios.sh"

need_xcode
maybe_upgrade_flutter

say "Looking for your iPhone…"
DEVICE=$(connected_iphone)
if [ -z "$DEVICE" ]; then
  cat <<'EOF'
No iPhone found. Do these, then press Enter:
  1. Plug the iPhone into the Mac with a cable and unlock it.
  2. Tap "Trust This Computer" on the iPhone if asked, and enter your passcode.
  3. iPhone: Settings → Privacy & Security → Developer Mode → On (the phone restarts).
     (The option appears after the phone has been plugged into a Mac with Xcode.)
EOF
  read -r -p "Press Enter when ready… " _
  DEVICE=$(connected_iphone)
  [ -n "$DEVICE" ] || fail "Still no iPhone. Open Xcode → Window → Devices and Simulators; the phone must appear there without warnings."
fi
echo "iPhone: $DEVICE"

ask_capabilities_once

say "Building a release version and installing it (5–10 minutes the first time)…"
if ! run_logged build/ios-install.log flutter run --release -d "$DEVICE" -t lib/main_production.dart --no-resident \
    && ! install_built_app "$DEVICE"; then
  cat <<'EOF'

The build was refused — almost always signing. Fix it once:
  1. Xcode opens the project now. Click "Runner" (left, top) → target "Runner"
     → "Signing & Capabilities".
  2. Tick "Automatically manage signing" and pick your Team (your Apple ID).
     If no team is listed: Xcode → Settings → Accounts → + → sign in.
  3. Close Xcode and double-click this file again.
EOF
  if [ -n "$(ls ios/.capabilities 2>/dev/null)" ]; then
    echo "If the error mentions HealthKit, App Groups, Sign in with Apple or a"
    echo "provisioning profile: in Xcode → Settings → Accounts, pick your paid team"
    echo "and press Download Manual Profiles, then try again. On a free Apple ID,"
    echo "turn the extras off instead:"
    echo "  bash scripts/capabilities.sh health off"
    echo "  bash scripts/capabilities.sh widget off"
    echo "  bash scripts/capabilities.sh apple off"
    echo "If it names ONOWatch, leave the watch app out for now:"
    echo "  bash scripts/capabilities.sh watch off"
  fi
  open ios/Runner.xcworkspace
  fail "Signing needs a one-time setup (see above)."
fi

say "Installed. ONO is on your iPhone."
cat <<'EOF'
If the phone says "Untrusted Developer" when you open it:
  Settings → General → VPN & Device Management → your Apple ID → Trust.
You can unplug the phone now; the app keeps working on its own.
Sign in with your email: the web app (https://eminhuseyn313.github.io/ono_flutter/)
uses the same account, and the two stay in sync. What was already on the phone
moves into the first account you sign in with.
Apple Watch (if it's in this build): on the iPhone open the Watch app →
  scroll to "Available Apps" → ONO → Install. If ONO isn't listed or won't
  install: on the watch, Settings → Privacy & Security → Developer Mode → On
  (it appears once the watch has been connected to Xcode: keep it on its
  charger near the Mac, unlocked, and open Xcode → Window → Devices and
  Simulators until the watch shows as ready). TestFlight needs none of this.
With a free Apple ID it runs for 7 days, then run this again (your data stays).
With the paid program it lasts a year; for no cable at all, use "ONO to TestFlight".
EOF
read -r -p "Press Enter to close…" _
