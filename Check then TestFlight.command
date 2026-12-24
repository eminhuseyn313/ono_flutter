#!/usr/bin/env bash
# Double-click: build ONO, open it on a simulated iPhone so you can look at
# it, then upload to TestFlight only if you say it looks right.
source "$(dirname "$0")/scripts/common.sh"
source "$(dirname "$0")/scripts/ios.sh"

need_xcode
maybe_upgrade_flutter

say "Step 1 of 2: building ONO for a simulated iPhone (a few minutes)…"
DEVICE=$(booted_iphone)
if [ -z "$DEVICE" ]; then
  DEVICE=$(xcrun simctl list devices available | grep -E '^\s+iPhone' | tail -1 | grep -oE '[0-9A-F-]{36}' || true)
  [ -n "$DEVICE" ] || fail "No simulated iPhone is installed. Xcode → Settings → Components: install iOS, then run this again."
  xcrun simctl boot "$DEVICE" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$DEVICE" -b >/dev/null 2>&1 || true
fi
open_simulator "$DEVICE"

run_logged build/ios-check.log flutter build ios --simulator --debug -t lib/main.dart \
  || fail "The check build failed. Send me the error lines above."
xcrun simctl install "$DEVICE" build/ios/iphonesimulator/Runner.app \
  || fail "Couldn't install on the simulated iPhone. Send me everything above."
xcrun simctl launch "$DEVICE" com.eminhuseynzade.ono >/dev/null 2>&1 || true

cat <<'TXT'

ONO is open on the simulated iPhone (offline copy: sign in or start a plan
to see Today and Me). Look at it, take screenshots if you like (⌘S in the
simulator saves one to the Desktop).

TXT
read -r -p "Step 2 of 2: does it look right? Upload to TestFlight now? [y/N] " OK
case "$OK" in
  y|Y|yes|Yes)
    ONO_WHICH=1 exec "$(dirname "$0")/ONO to TestFlight.command" ;;
  *)
    echo "Not uploaded. Tell me what looks wrong and I'll fix it."
    read -r -p "Press Enter to close…" _ ;;
esac
