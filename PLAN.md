# Open Pause — Technical Plan (v1)

Status date: 2026-12-15. Inputs: `doc/PausePoint_Product_Idea_and_Development_Blueprint.docx`, `doc/Pause_Beyond_PausePoint_Product_Ideas.pdf`, plus fresh checks of Play policy and Android/iOS platform behaviour.

## 1. Verdict

The idea is feasible on both platforms, but **not by the same mechanism and not with the same guarantees**:

| | Android | iOS |
|---|---|---|
| Choose apps | Yes (launcher-intent query, no `QUERY_ALL_PACKAGES`) | Yes (FamilyActivityPicker, opaque tokens) |
| Interrupt on open | Yes, after the OS reports the app in the foreground (best-effort, tens–hundreds of ms) | Yes, system shield (ManagedSettings), *before* the app is usable |
| Our own UI at that moment | **Full control** (native overlay) | **Very limited** (ShieldConfiguration: title/subtitle/icon/2 buttons) |
| Gating risk | Policy + OEM behaviour | Apple entitlement approval + extension limits |
| Can be built/tested on this PC | **Yes** (SDK + Pixel_6a emulator present) | **No** — needs a Mac, Xcode, a physical iPhone (Screen Time APIs do not work in Simulator) and an Apple Developer account |

## 2. Findings that change the blueprint

1. **Do not build Android on AccessibilityService.** Google Play's policy lists "monitoring apps" and "automation tools" as *not* accessibility tools; non-tool use needs prominent in-app disclosure, a Play Console declaration and a demo video. Android 17 adds an Advanced Protection Mode rule that revokes the API from non-accessibility-tool apps and blocks new grants (reported by The Hacker News, 2026-03-16; secondary source — re-check Google's Android 17 docs). Many competitors still use it because it is the only way to get near-instant detection, so keep it as an *optional later "fast mode"*, never the foundation.
2. **Android foundation = UsageStats polling + `TYPE_APPLICATION_OVERLAY`**, run from a user-visible foreground service. Policy-lighter (the Play sensitive-permission pages I read mention SYSTEM_ALERT_WINDOW only as "send users to system settings" and do not list Usage Access as restricted; still confirm in Play Console at submission). Cost: a poll interval of detection delay plus overlay attach time. This must be **measured**, not assumed.
3. **Android overlay UI must be native views, not Flutter.** Starting/attaching a Flutter engine for each pause costs far more than the interruption can tolerate. Pre-build the overlay view once and just attach/detach it.
4. **iOS: Apple's Family Controls (Distribution) entitlement is the go/no-go gate.** Developer-forum reports in 2025–26 range from a few days to 4+ weeks with no status updates. Request it now; it costs nothing and runs in parallel.
5. **iOS shield is not a Flutter screen and not a free-running timer.** `ShieldActionDelegate` responses are only `.none`, `.defer`, `.close`, and extensions cannot open the main app. Design the iOS flow around that (see §5) and prototype before promising a countdown.
6. **iOS fallback that needs no entitlement:** a Shortcuts "App is opened" automation that launches Open Pause (the approach one sec popularised). Weaker (user sets it up per app, brief app flash) but available if the entitlement is slow or denied.

7. **Verified on an Android 16 emulator (see `open_pause/TEST_REPORT.md`):** the UsageStats + overlay approach works end to end — median 93 ms (min 41, max 216) from the OS "app resumed" event to the pause screen's first frame, with a pre-built native view. Two things only testing revealed: (a) transient system UI such as an app's own permission prompt must be ignored or it dismisses the pause; (b) **some apps hide all third-party overlays** (the system Settings app does; banking/password apps may) — these cannot be paused this way.

## 3. Stack decision

**Flutter (shared UI) + Kotlin (Android enforcement) + Swift (iOS Screen Time extensions).** Reasoning:

- Enforcement surfaces are native on *any* stack, so going fully native would not remove that work — it would only duplicate the ordinary UI (onboarding, app rules, settings, insights) twice.
- The things users feel as "lag" — overlay appearance and iOS shield — are native in this design. Flutter only renders screens where a ~16 ms frame budget is easily met.
- Cost to accept: platform-channel glue, and on iOS the FamilyActivityPicker (SwiftUI) must be presented from native code over the Flutter view.
- Revisit trigger: if after the iOS spike >50 % of iOS work is extension code and the Flutter UI shrinks to a few screens, fully-native SwiftUI + Compose becomes competitive. Decide then with data.
- Dependencies kept minimal: no third-party Screen-Time plugins (immature, would hide the exact behaviour we need to control). State: plain `ChangeNotifier` now; adopt Bloc only if complexity demands it. Local data: native event store now; Drift when insights need queries.

## 4. Architecture

```
Flutter UI ── AppController ── PausePlatformService (MethodChannel "openpause/platform")
                                   │
        ┌──────────────────────────┴───────────────────────────┐
   Android (Kotlin)                                    iOS (Swift)
   ProtectionService (foreground)                      Runner: FamilyControls auth + picker
     └ UsageObserver (poll queryEvents)                ShieldConfiguration ext
     └ OverlayController (native view, pre-built)      ShieldAction ext
   ConfigStore (SharedPreferences)                     DeviceActivityMonitor ext (re-shield)
   EventStore (local jsonl)                            App Group container (shared config/events)
```

Rule: Flutter never touches platform tokens/enforcement; it sends config and reads event summaries.

## 5. iOS flow to prototype on a Mac (Phase 3 spike)

1. Main app requests `.individual` FamilyControls authorization, user picks apps in FamilyActivityPicker; selection saved in the App Group; main app applies `ManagedSettingsStore.shield.applications`.
2. User opens a shielded app → system shield (custom title/subtitle/buttons: "Go back" / "Continue").
3. "Continue" in ShieldAction: remove that token from the store (extensions may write to it), schedule a `DeviceActivity` interval for the grace period, return `.defer`/`.close` as validated.
4. DeviceActivityMonitor `intervalDidEnd` re-applies the shield.
5. **Unknowns to resolve on-device:** does shield re-render give a usable countdown (e.g. "Continue" label updates after `.defer`)? Reliability of re-shield timing; behaviour on TestFlight vs debug builds (forum reports token mismatch).

## 6. Phases and gates

| Phase | Work | Gate |
|---|---|---|
| 0 | **Request Apple Family Controls entitlement now.** Decide min OS: Android 10 (API 29)+, iOS 16+ | Entitlement status known |
| 1 (done in this repo) | Flutter shell + Android MVP: permissions, app picker, pause overlay, continue/back, grace, basic stats | Works on emulator, measured latency |
| 2 | Android hardening on real devices (Pixel, Samsung, Xiaomi, OnePlus): OEM battery killers, reboot restart, process death, rotation, multi-window, back/home from overlay | No stuck overlay, <N ms median overlay latency documented |
| 3 | iOS spike on Mac/iPhone per §5; go/no-go on shield flow | Flow works on device, entitlement approved |
| 4 | iOS MVP + parity table | |
| 5 | Pause styles (breathing/intent prompt), per-app rules, schedules, insights | |
| 6 | Optional Android accessibility "fast mode" (only if measured latency is unacceptable *and* policy/APM risk accepted) | |
| 7 | Privacy policy, store listings/declarations, closed beta | |

Later ideas from the second document (Attention Budget, coach, challenges, desktop) stay out until the core is proven.

## 7. Known risks

- Android: app can be visible for a moment before the overlay (inherent). OEM task killers may stop the service (diagnostics screen + battery-settings shortcut needed). Overlay permission screens differ per OEM.
- Android: Usage Access events can lag or be missing on some OEM builds; verify per device.
- iOS: entitlement delay/denial; shield UI limits; extensions run under tight memory limits (exact numbers unverified — measure on device and keep them tiny).
- Cross-platform: never claim identical behaviour or "blocks before first frame" on Android.

## 8. Status of this repository

`open_pause/` — Flutter app with the Android MVP (Phase 1 done on emulator; results in `open_pause/TEST_REPORT.md`). iOS targets are scaffolded by Flutter but contain **no** Screen Time code yet (needs Mac).

### Next steps, one at a time (each: build → test → report)
1. ~~Restart protection after reboot / app update~~ — done and tested on emulator (`TEST_REPORT.md` #17–20).
2. ~~Exclude apps that hide overlays (Settings) from the picker and show an in-app note.~~ — done (`TEST_REPORT.md` #22).
3. (Started: Samsung SM-E066B / Android 17 — found and fixed banking-app overlay hiding with `PauseActivity`, see `TEST_REPORT.md` #28–34.) Real-device run on at least one Pixel + one Samsung/Xiaomi: re-measure latency, battery drain over a day, OEM kill behaviour.
4. Screen-off/on, split-screen, rotation, TalkBack, large fonts on the pause screen.
5. ~~Pause styles (intent prompt, quiet countdown)~~ — done (`TEST_REPORT.md` #23–26). Per-app overrides still open.
6. iOS spike on a Mac (§5) — and file the Apple Family Controls entitlement request now.


## 9. Pause activities: more than breathing (plan, added 2026-12-15)

### 9.1 Goal
Let the user pick what happens when a chosen app opens, from a catalog of "pause activities", per app or as one default. Android can do all of them; iOS cannot (see 9.4), so the catalog is split into **rich** (needs our own screen) and **text-only** (works inside the iOS system shield).

### 9.2 Catalog
| # | Activity | What the user does | Android | iOS shield (text-only) | iOS rich (needs app in foreground) |
|---|---|---|---|---|---|
| 1 | Breathing circle (done) | Wait and breathe | yes | no (no animation) | yes |
| 2 | Quiet countdown (done) | Wait | yes | no (no live countdown) | yes |
| 3 | Ask my intent (done) | Pick a reason | yes | partly (reason cannot be picked; show it as a question) | yes |
| 4 | Box breathing 4-4-4-4 | Follow in / hold / out / hold | yes | no | yes |
| 5 | Time check | Read "opened 7 times today, 23 min" | yes | yes (counter in App Group, shown as subtitle) | yes |
| 6 | Hold to continue | Press and hold a button 3 s | yes | no | yes |
| 7 | Tiny challenge | Solve 3 easy sums or type a short phrase | yes (typing needs the activity, not the overlay) | no | yes |
| 8 | Reflection line | Type one sentence on why / how you feel (kept on device) | yes (activity) | no | yes |
| 9 | Quote or affirmation | Read a rotating line | yes | yes (title or subtitle) | yes |
| 10 | Look away 20-20-20 | Look 20 s into the distance | yes | no | yes |
| 11 | My alternative | Shows the user's own "instead: call mum / read 5 pages" | yes | yes (subtitle) | yes |
| 12 | Shuffle | Random pick from the user's chosen set | yes | yes (text ones only) | yes |
| 13 | Escalation | More opens today = longer / harder activity | yes | partly (subtitle wording) | yes |

Recommended first batch: **4, 5, 6, 9, 11** (cheap, native views only, useful on both platforms), then 7 and 8 (need the full-screen PauseActivity for the keyboard), then 12 and 13.

### 9.3 Android design
- Turn the pause screen into **modules**: `PauseModule { id; bind(container); canContinue(); onDone(result) }`. `OverlayController` keeps the countdown, buttons, host switching (overlay to PauseActivity) and event logging; each module only fills the middle of the screen. Breathing, Quiet and Intent become modules 1-3 with no visible change (regression-test first).
- Keyboard rule: overlay windows cannot take text input, so modules that need typing (7, 8) must wait until the screen is in `PauseActivity`, and are skipped (fall back to Quiet) if the activity launch was refused.
- Config: `pauseStyle` becomes a profile `{type, seconds, params}` with a global default plus per-app override, stored in `ConfigStore` and mirrored to Dart. Event log gets `module` and `result` fields (stays on device).
- UI: Pause style screen with a preview button for each activity; per-app override from the app picker row.
- Tests per module: first-frame latency (must stay near the current overlay numbers), Continue gating, Back/Home, rotation, large fonts, TalkBack, and the Samsung + AlfaPay run.

### 9.4 iOS: what is possible (researched 2026-12-15, check again before building)
- The system shield is Apple's UI. We only set title, subtitle, icon, colors and two button labels (`ShieldConfigurationDataSource`). No custom views, no animation, no live countdown, no text input. So 1, 2, 4, 6, 7, 8, 10 **cannot** run inside the shield.
- The shield buttons run `ShieldActionDelegate`, which can only answer `.none`, `.defer` or `.close`. Apple has no supported way to open the main app from it; developers report `UIApplication.open` and `NSExtensionContext` are unavailable there, and that a Darwin notification can signal the app but not bring it forward ([forum thread](https://developer.apple.com/forums/thread/766644), [forum thread](https://developer.apple.com/forums/thread/783532)). Treat third-party workarounds as unverified.
- **Route A (shield only, no custom screens):** text-only activities (5, 9, 11, 12) shown in the shield; "Continue" removes the shield for the grace window and `DeviceActivityMonitor` re-shields.
- **Route B (rich activities via Shortcuts):** the user adds a Shortcuts "App is opened" automation per app that runs an Open Pause action, which opens our app in the foreground to show any activity, then sends the user on to the target app. This is how one sec works on iOS ([one sec setup](https://tutorials.one-sec.app/setup-ios)). Needs no Family Controls entitlement, but each app needs a manual automation and a brief flash of the target app is likely.
- **Route C (hybrid, to test):** shield "Continue" closes the shield and posts a local notification "Tap to start your pause"; tapping it opens Open Pause for the rich activity. Unverified that an extension may post it reliably on all iOS versions.
- The Family Controls (Distribution) entitlement gates A and C. Request it now; reports range from days to 4+ weeks.

### 9.5 "Check on iOS": what can and cannot be done right now
- This machine is Windows with no Mac, so nothing iOS can be built or run here. The Simulator also cannot run Screen Time APIs, so a real iPhone is required.
- Needed: a Mac with Xcode (own, borrowed or cloud), one iPhone on a current iOS, and an Apple Developer account (paid) for the entitlement.
- First iOS spike (about 1-2 days once the Mac exists): (1) Route B end to end with a stub Open Pause action; (2) shield with a custom text and Continue/Go back; (3) measure whether the Route C notification fires from the extension; (4) record the real behaviour in TEST_REPORT.md before promising any activity on iOS.

### 9.6 Order of work
1. ~~Refactor to modules (no visible change), re-run the existing Samsung tests.~~ Done (TEST_REPORT #35-40).
2. ~~Add activities 4, 5, 6, 9, 11~~ done; the picker has chips and a help line, previews still open.
3. Per-app override and shuffle.
4. Activities 7 and 8 (typing, activity-only).
5. iOS spike once a Mac and iPhone are available; file the entitlement request now.
