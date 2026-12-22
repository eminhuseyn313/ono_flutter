# Standards ONO is measured against

Emin, 22 Dec 2026: "as with Paya, find the standards and the best apps first, and base every redesign, fix and feature on them." Each row: the standard, where ONO stands, what to do. Checked 22 Dec 2026; re-check before release.

## 1. Apple Human Interface Guidelines (iOS)

| Standard | ONO today | To do |
|---|---|---|
| Tap targets at least 44 × 44 pt | Tested (`tap_targets_test.dart`) on the main screens | Keep; the redesign mocks follow it (chips raised to 44 pt) |
| Dynamic Type, Body 17 pt at default | Text scales; every route tested at 135% | Test the largest accessibility sizes too |
| Clear contrast | Calm light palette; grey #6B665E on #F7F5F1 passes 4.5:1 | Keep checking new greys |
| iOS 26 "Liquid Glass": floating tab bar that shrinks on scroll; adopt the system component, brand colour shows through | Custom flat tab bar | Proposal: floating tab bar after the redesign pick |

## 2. What the best habit and progress apps do

| Standard (source) | ONO today | To do |
|---|---|---|
| Check-in under 30 seconds (Streaks) | One tap ticks an item; the morning check-in has several fields | Proposal: a 3-tap quick check-in, details optional |
| A missed day is data, not a verdict; forgiveness keeps people (Finch, Streaks' Skip, Duolingo's streak freeze) | Never miss twice, emergency skips, minimum days, sick days | Already ahead; keep the wording kind |
| Fewer features, less friction: "the app you open automatically" | Many tools, now grouped and searchable | Redesign: one action on Today, the rest a tap away |
| Reminders at the moment that fits, not generic 9 am pushes | If-then cues, reminders timed from your day | Keep |
| Health & fitness apps keep about 3–10% of people at day 30; the best show value at once | First week guide, For you ideas at the end of the plan builder | Measure it in TestFlight (proposal: opt-in, counts only) |

## 3. App Store review (health data)

| Standard | ONO today | To do |
|---|---|---|
| HealthKit apps must have a privacy policy | Draft in `docs/PRIVACY_POLICY.md` | Emin approves; publish; add the link in App Store Connect |
| Privacy labels declare health and fitness data | Not filled yet | Fill in at submission (Health & Fitness, Contact info, User content; not used for tracking) |
| Health data never for advertising; shared only with services that serve the user | Never sold or used for ads; with the AI brief switched on, the week's average sleep goes to the AI service | Say so in the policy and privacy labels; keep weight and raw Health data on the device |
| A demo account for App Review (sign-in required) | None | Emin makes one with email and password |

Sources: Apple HIG (developer.apple.com/design/human-interface-guidelines), Apple design tips (developer.apple.com/design/tips), WWDC25 "Get to know the new design system" (developer.apple.com/videos/play/wwdc2025/284), Apple HealthKit (developer.apple.com/healthkit), App privacy details (developer.apple.com/support/app-privacy-on-the-app-store), Zapier and Jotform habit-tracker reviews 2026, Duolingo streak research blog, Mobbin "Streaks are about losing" (859 streak designs), OneSignal 2024 and Business of Apps health & fitness benchmarks.
