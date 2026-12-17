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


## 10. Building all of this on iOS (research, 2026-12-15)

Nothing here is built or tested: this machine has no Mac, and the Simulator cannot run Screen Time APIs. Sources are Apple forum threads, one sec's docs and one community write-up, so treat each "works" as unverified until the Mac spike (9.5).

### 10.1 Three ways to get an interruption on iOS
| Route | How it works | Needs | Strength | Weakness |
|---|---|---|---|---|
| A. Screen Time shield | FamilyControls picks apps, ManagedSettings shields them, a ShieldConfiguration extension styles the system shield, a ShieldAction extension handles its 2 buttons, DeviceActivityMonitor re-shields. | Family Controls (Distribution) entitlement; real iPhone. | Instant, no polling, survives reboot, cannot be hidden by the target app, no battery cost. | Text, icon, colours and 2 buttons only. Cannot open our app. Re-shield timing is coarse (below). |
| B. Shortcuts + App Intent (the one sec model) | User adds a Shortcuts "App is opened" automation per app. It runs our App Intent. The intent checks a short-lived "launch pass" in an App Group; no pass: it opens Open Pause in the foreground, which shows ANY pause screen, then writes a pass and opens the target app by URL scheme. iOS 26 intents can declare `supportedModes = [.background, .foreground(.dynamic)]`, which a community clone uses to avoid the automation looping. | No entitlement. Apple Developer account, Mac, iPhone. iOS 26+ for the loop fix. | Full custom UI: all 8 styles, typing, hold, animation. | One automation per app set up by the user (iOS 27 can import automations but the user must still switch them on); the target app may flash before ours opens; the loop fix is one author's report and must be tested. |
| C. Hybrid | Shield (A) is the gate; its Continue button closes the shield and posts a local notification; tapping it opens Open Pause for the rich pause; then the shield is removed for the grace window and the target app is opened. | Entitlement + notification permission. | Rich UI plus system-level gating. | Extra tap and about a second of delay; notifications can be delayed or summarised; a forum reports an App Store rejection (guideline 2.5.1) for launching the host app directly from the shield extension, so only the notification route is safe. |

### 10.2 Feature by feature
| Android feature (built) | iOS route A (shield) | iOS route B (Shortcuts + intent) |
|---|---|---|
| Detect that a chosen app opened | The OS does it; no service. | The automation does it. |
| Restart after reboot / update | Shields persist in the ManagedSettings store; nothing to restart. | Automations persist; nothing to restart. |
| Pause cannot be hidden by banking apps | Yes: it is system UI. | Our app is a normal foreground app, so yes. |
| Per-app choice | Yes: the shield extension receives the app token and can look up that app's config in an App Group. | Yes: each automation runs our intent with an app parameter. |
| Breathing, Box breathing | No (no animation). Best effort: static title "Breathe in..." text. | Yes. |
| Quiet countdown | No live countdown on the shield. | Yes. |
| Ask my intent | No (only 2 buttons). | Yes. |
| Time check | Opens count: yes (count shield displays in the App Group, show it in the subtitle). Minutes in app: no. | Opens count: yes. Minutes: no documented way (see 10.3). |
| Hold to continue | No. | Yes. |
| Quote, My alternative | Yes, as title/subtitle text. | Yes. |
| Continue + grace window | Remove the shield for the app, then re-shield. See 10.3: minimum interval problem. | The launch pass has an expiry we choose, so any grace length works. |
| Go back | Shield secondary button: close. | Our Go back: return to the Home Screen is not possible to force; we can only end our screen, so the user lands in Open Pause or the previous app (to be tested). |
| Stats (pauses, went back, continued) | Count in the extensions via App Group. | Count in the app. |

### 10.3 Known limits to design around
- **Re-shield timing:** DeviceActivity schedules have a reported 15 minute minimum interval, and a forum thread reports `intervalDidEnd` not firing for a non-repeating timed unlock. Our 30 s, 1 min and 5 min grace options may therefore be impossible on route A; test thresholds, `intervalDidStart` tricks and a guard that reads an App Group "unlock until" time.
- **Usage minutes:** DeviceActivityReport runs in a read-only sandbox; its data cannot be sent to the main app by any documented route. So "min in the app" is display-only in a report view, not usable inside a pause screen.
- **Extension writes:** the report extension cannot write to the App Group; shield and monitor extensions can (to be confirmed on a device).
- **Shield buttons:** a ShieldAction responds with `.none`, `.defer` or `.close`; no supported way to open the parent app. A TestFlight-only bug (shield not clearing after a custom button) is reported; test on TestFlight early.
- **Entitlement:** request at developer.apple.com (Family Controls Distribution). 2026 reports: a few days to 4+ weeks, no published turnaround; approval is team-wide but extension bundle IDs have caused profile problems.
- **System apps:** whether Settings and other system apps can be shielded is unverified.

### 10.4 Recommended build order for iOS
1. **Route B first** (no entitlement wait): Flutter app on iOS (already scaffolded), plus a native Swift App Intent target. Rebuild the pause modules for iOS as Flutter widgets (Android keeps native views because they must be fast inside a service; on iOS our own app is in the foreground, so Flutter is fine). Share config and passes through an App Group via a small Swift channel.
2. **File the Family Controls request now**, in parallel.
3. **Route A** once approved: text-only shield with the four text styles, per-app config, opens counter.
4. **Route C** only if the notification hand-off tests well.
5. Same event log format as Android (SHOWN, CONTINUED with reason, WENT_BACK) in the App Group.

### 10.5 What I can do from this Windows machine
Write the Swift sources (App Intent, ShieldConfiguration, ShieldAction, DeviceActivityMonitor, App Group helper) and the Flutter iOS pause screens, but I cannot compile or run them. Adding the extension targets and capabilities needs Xcode on a Mac. Expect fixes on the first real build.

## 11. iOS code written, untested (2026-12-15)

Written on Windows, never compiled: `open_pause/ios/` Swift (shared store, channel, App Intent,
three Screen Time extensions) and the Flutter side (`PauseScreen` with all 8 styles, iOS apps
screen, `getPendingPause` / `completePause` / `pickApps`). Dart is covered by widget tests
(`test/pause_screen_test.dart`). Mac setup and the spike checklist are in
`open_pause/ios/IOS_SETUP.md`.

## 12. UI redesign and customization (2026-12-15)

Done: bottom tabs (Home, Styles, Appearance); Styles are multi-select with a random mix (never
the same twice in a row) and a preview per style; Appearance has theme mode, 10 accent colours
plus a custom hue slider, and three pause-screen backgrounds (navy, tinted, black) with a live
preview. The accent and background also colour the native Android pause screen. Swift store and
channel carry the same settings (uncompiled). Ideas not built: per-app styles, light pause
screens, custom backgrounds or images, fonts.

## 13. Mindful theme, photo backgrounds, animation upgrade (2026-12-16)

Reference: a "Mindful Pause" style screen (pure black, dark grey cards with thin borders, a centred
pause card over a background picture, thin progress bar, stats row, white pill button).

Flutter side (done, widget-tested only, not yet run on a device):
- New defaults: dark theme, black pause background, soft lavender accent (Mist). Pure-black dark
  scheme, thin-bordered dark cards, pill buttons.
- Pause screen: "Card" layout (centred dark card) or "Full screen"; progress bar; stats row
  (today's usage and opens; iOS shows opens only); white "Go back" pill and an outlined "Continue"
  pill that fills while the countdown runs; fade/slide entrance; ambient accent glow.
- Backgrounds: Black, Charcoal, Midnight, Dusk, Forest, Tinted, or the user's own photo
  (gallery, darkness 0-90 %, soft blur on/off). The photo is copied into app storage.
- Appearance tab: live preview of the real pause card, theme, accent presets plus hue slider,
  background tiles, layout, stats switch, breathing pace (balanced/calm/deep), haptics, reduce motion.
- Styles tab: pause-length slider (5-60 s) instead of chips. Two more styles: Look away (20 s) and
  Tiny challenge (a quick sum). Ten styles in total.
- All animations are redrawn: breathing orb with glow and ripples, box breathing with a travelling
  light, drifting rings for Look away, a drawn ring for Hold, count-up for Time check.

Swift side (written, uncompiled): the same new settings in `SharedStore` and the channel, plus
`setBackgroundImage` / `clearBackgroundImage` (photo copied into the App Group container).

Still to do: the native Android pause screen (Kotlin) has to be matched to this design and
checked against the Flutter one; verify everything on the Samsung phone, light pause screens,
per-app styles, TalkBack and large-font checks, compile the Swift on a Mac.

Update 2026-12-16 (device check): the native Android pause screen now follows this design and was
checked on the Samsung phone (see TEST_REPORT checks 55-62). Poppins is bundled and used in both the
Flutter app and the native pause screen. Remaining: full-screen layout, haptics, reduce motion,
TalkBack and large fonts on the device; the cold-start delay (Android reports a launch about 1 s late;
the optional Accessibility "fast mode" is the known fix); iOS Swift still uncompiled.

Update 2026-12-16 (photo size): tap the photo in Appearance to open it full screen; pinch to zoom, drag to
move, or pick Fill / Fit / Stretch. Same settings on Android, Flutter and the Swift store. See
TEST_REPORT 63-68.

## 14. Speed and battery pass (2026-12-16)
- The late pause is Android's UsageStats reporting floor (~200 ms after launch) plus our own poll/draw time, not Flutter. Fixes shipped: adaptive poll (100/200/400/800 ms), incremental event query, cached package lookups, activity launch after first frame, no entrance fade, poll loop stopped while the screen is off, Flutter UI auto-closes 45 s after backgrounding.
- Still open: an optional Accessibility "fast mode" (event-driven, removes most of the remaining delay and all polling) needs the Accessibility permission, has Play-policy caveats and Android 17 Advanced Protection can revoke it, so it is not on by default. Real multi-hour battery measurement and Samsung battery-manager behaviour need a day of real-phone use.

## 15. Hobbies with pictures, suggestions and a black splash (2026-12-16)
- A hobby is now a name plus an optional picture (stored privately; deleted when the hobby or picture is removed). Quick picks, 18 suggested ideas and "Add your own" are on the Hobbies screen. Old plain-name saves still load.
- Contacts come from the phone's own picker, so no contacts permission is held.
- The splash is black with the lavender icon on every Android version.
- iOS: none of the call, hobby-picture or quote-library features are wired in Swift yet; iOS returns no picker result and shows the same text-only fallbacks.


## 16. First-run permissions, defaults and prompts (2026-12-17)
- **Setup gate:** on Android the app shows only the permission setup guide until Usage access and Display over other apps are on. Notifications and unrestricted battery are listed as recommended.
- **Denied access help:** a "Switch greyed out?" tile explains Android's Restricted settings block for APK installs and opens App info (`openAppInfo` channel call, also stubbed in the iOS Swift).
- **Battery push:** a popup on Continue and on every launch while battery is restricted. It lists the consequences and offers "Not now".
- **Apps:** none chosen means the picker opens by itself; the protection switch sends you there too and starts protection on return.
- **Defaults:** all styles in the mix, full-screen layout (native `ConfigStore` and Dart fallbacks).
- **Next:** per-app styles, a first-run tour of the Styles tab, and real-day battery measurement.