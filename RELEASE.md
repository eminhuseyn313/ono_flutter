# ONO — from Simulator to the App Store

Bundle ID: `com.eminhuseynzade.ono` · Name: **ONO** · iPhone only · version in `pubspec.yaml` (`1.0.0+1` = version 1.0.0, build 1).

## 1. Simulator (today)
Double-click **ONO Simulator** in the `ono_flutter` folder. Xcode 27 shows the simulated iPhone in Device Hub; older Xcode uses the Simulator window.

## 2. Your iPhone for a few days
Double-click **ONO on iPhone** with the phone plugged in and unlocked. It walks you through:
- Trust This Computer.
- Developer Mode.
- One-time signing in Xcode: pick your Team under Runner → Signing & Capabilities.
- Trusting the developer on the phone.

The app runs on its own once installed; data stays on the phone.

How long it runs:
- **Free Apple ID:** the app stops opening after 7 days. Run the installer again; your data is kept.
- **Apple Developer Program ($99/year):** it lasts much longer. It's also needed for steps 3–4.

## 3. TestFlight (recommended)
TestFlight installs ONO from Apple, with no Mac or cable, and builds last 90 days. Internal testers (you) need no App Review.

Once:
1. Apple Developer Program: done.
2. Xcode → Settings → Accounts: sign in with that Apple ID; team `XYY5Y3F4W5` should show.
3. In App Store Connect (appstoreconnect.apple.com), go to Apps → **+** → New App:
   - Platform: iOS
   - Name: ONO (pick another if it's taken)
   - Bundle ID: `com.eminhuseynzade.ono`
   - SKU: `ono`
   If an agreement is waiting under Business, accept it.

Every time: double-click **ONO to TestFlight**. It updates the code, builds with the next build number (the commit count, so it always goes up), and uploads (`ios/ExportOptions-TestFlight.plist`). Apple emails you when the build is processed (5–15 minutes).

The first time only: App Store Connect → ONO → TestFlight → Internal Testing → add yourself. On the iPhone, install the **TestFlight** app, accept the invite and install ONO. Later uploads appear there by themselves.

### Xcode Cloud: every push becomes a TestFlight build (Emin, 16 Nov 2026)
Apple builds ONO on its own Macs when `main` changes and sends it to TestFlight; nothing to run. Free with the paid program (25 hours a month; one iPhone + Mac build is roughly 30–40 minutes).
- `ios/ci_scripts/ci_post_clone.sh` and `macos/ci_scripts/ci_post_clone.sh` call `scripts/xcode_cloud_setup.sh`: install Flutter stable, `pub get`, switch on health, widget, apple and watch (iPhone), `flutter build <platform> --config-only` from `lib/main_production.dart` with `CI_BUILD_NUMBER`, `pod install`.
- Build numbers: Xcode Cloud's own. Set App Store Connect → ONO → Xcode Cloud → Settings → Build Number → next build number **1000**, above the launcher's builds (commit count + 100). After that, the launcher's lower numbers are refused, so Xcode Cloud is the way to upload.
- Set-up once (Xcode on the Mac): open `ios/Runner.xcworkspace` → Product → Xcode Cloud → Create Workflow → product ONO → grant access to the GitHub repo when asked → edit the workflow: Start Condition = Branch Changes on `main`; Action = Archive, iOS, TestFlight (Internal Testing only); Post-Action = TestFlight Internal Testing → group "Me". Then a second workflow for the Mac: in App Store Connect → ONO → Xcode Cloud → Manage Workflows → duplicate it, set the project to `macos/Runner.xcworkspace`, scheme Runner, Archive macOS.
- A failed build emails you; its log is in App Store Connect → Xcode Cloud → the build → ci_post_clone.

### Mac and other people (Emin, 16 Nov 2026)
- **Mac:** ONO to TestFlight asks "1) iPhone 2) Mac 3) both". The Mac app shares the iPhone app's record (same bundle ID). Once: App Store Connect → ONO → Add Platform → macOS. Testers install the **TestFlight** app from the Mac App Store; no Terminal, which suits a managed work Mac. Logs: `build/mac-testflight.log`, `build/mac-upload.log`.
- **Testers who aren't you (external testing):** App Store Connect → ONO → TestFlight → External Testing → + group (e.g. "Friends"), add the build, fill Test Information (what to test, a feedback email, and a sign-in for the reviewer — ONO needs an account, so create a test account with email and password). The first build of each version goes through a short Beta App Review (usually a day). Then add testers by email or switch on a **public link** to share. Up to 10,000 testers; builds last 90 days.
- **Feedback:** testers take a screenshot in ONO (or open TestFlight → ONO → Send Beta Feedback) and write a note; it arrives under TestFlight → Feedback, with crashes beside it.

If the upload is refused, the launcher says why and opens the archive in Xcode; Distribute App → App Store Connect → Upload does the same by hand.

## 4. Public App Store release
In App Store Connect you also need:
- **Screenshots** for the 6.9" iPhone (1320 × 2868). Take them in the Simulator (iPhone 17 Pro Max) with ⌘S.
- **Description**, keywords, support URL, and a **privacy policy URL**.
- **App Privacy**: in offline mode ONO collects nothing ("Data Not Collected"). If you switch to the Supabase build, declare the account email and the health/fitness data you sync.
- **Age rating** questionnaire, category (Health & Fitness or Productivity), and pricing.

- **Partner & circle** needs its tables once: `supabase db push` (migration `20261223120000_circles.sql`). Until then the screen says it couldn't reach the server.
- **Account deletion** (Apple guideline 5.1.1(v)): Me → Settings → Your data & privacy → **Delete my account**. It needs the `delete-account` function deployed once: `supabase functions deploy delete-account` (it uses only keys Supabase sets itself). Until then the button says the account could not be deleted, after deleting the data.
- **Demo account for App Review**: sign up in the app with an address you control (for example a `+review` alias of your email) and a password used nowhere else, build a short plan, then put both in App Store Connect → ONO → App Review Information → Sign-in required.
- **Sign in with Apple**: Supabase → Authentication → Sign In / Providers → Apple → on, Client IDs `com.eminhuseynzade.ono`. Native sign-in on the iPhone and Mac needs only that (no secret key) — the key and Services ID are for the web only.

The app ships with no one's plan (Emin's decision, 14 Nov 2026): a newcomer builds their own at `/start`, and Emin loads his own plan from his account. So a public release needs no content changes, only the steps above.

## Apple Health, widget, Lock Screen timer, Sign in with Apple
These need a paid team (a free Apple ID can't sign them). **ONO on iPhone** and **ONO to TestFlight** ask once: "Paid Apple Developer Program? [Y/n]". Yes switches on:
- `health`: Apple Health (sleep, HRV, weigh-ins).
- `widget`: the Home and Lock Screen widget. It also carries the Lock Screen timer: a Live Activity counting down deep-work blocks, tool timers and rest between sets on the Lock Screen and in the Dynamic Island.
- `apple`: Sign in with Apple.

Each launcher run now prints which extras the build has ("Extras in this build: …"). `bash scripts/capabilities.sh ask` makes the next run ask again. If a build fails, the launcher prints the lines that matter and keeps the whole log in `build/ios-install.log` (TestFlight: `build/ios-testflight.log`, `build/ios-upload.log`).

### Apple Watch
Installing on the iPhone puts the watch app inside it; the watch gets it from the iPhone's **Watch** app → Available Apps → ONO → Install.
- From **ONO on iPhone** (a development build), the watch needs Developer Mode: on the watch, Settings → Privacy & Security → Developer Mode → On. The switch appears only after the watch has met Xcode: watch unlocked, on its charger near the Mac, iPhone plugged in, then Xcode → Window → Devices and Simulators until the watch shows as ready (this can take several minutes the first time).
- From **TestFlight** none of that is needed: install ONO from TestFlight, then Watch app → ONO → Install.

Then once more: "Apple Watch app? [Y/n]" (`watch`): today's list to tick, the first of today's three and running timers on the wrist. It's asked on its own because it is another app to build: if a build error names ONOWatch, `bash scripts/capabilities.sh watch off` and the rest still installs.

After installing: Me → Settings → **ONO around your iPhone** says where to add the "Today's list" widget, how to set ONO's Focus filter (Settings → Focus → Work → Focus Filters → ONO), and how to install the watch app (Watch app on the iPhone → ONO → Install).

To change one later, run this in the `ono_flutter` folder:
```bash
bash scripts/capabilities.sh health on    # or off; also widget, apple, watch
bash scripts/capabilities.sh status
```
The choice is remembered and re-applied after every update. Don't add these by hand in Xcode: the launchers reset hand edits to the project.

If signing complains about a profile after switching them on: Xcode → Settings → Accounts → your team → Download Manual Profiles, then run the launcher again. Automatic signing registers the App ID's capabilities and the app group by itself.

### Sign in with Apple: one setting in Supabase
The button calls Apple on the phone and hands Supabase the token, so no secret key is needed:
1. Open supabase.com/dashboard → project **Ono** → **Authentication** (left bar) → **Sign In / Providers** (older dashboards: Providers).
2. Find **Apple** in the list and open it. Switch **Enable Sign in with Apple** on.
3. **Client IDs**: `com.eminhuseynzade.ono` (exactly; this is the app's bundle ID). Leave **Secret Key (for OAuth)** empty: it's only for signing in on the web. Save.

Until then the button says Sign in with Apple isn't switched on yet (the server log reads "Provider (issuer https://appleid.apple.com) is not enabled"). Nothing in the app needs rebuilding after you switch it on.

Use the Apple ID whose email is your ONO email and choose **Share My Email**: Supabase then signs you in to the same account (same verified email). "Hide My Email" makes a separate, empty account. Until the provider is on, the button says Sign in with Apple isn't switched on yet.

Minimum iOS is 16.2 (Live Activities).
