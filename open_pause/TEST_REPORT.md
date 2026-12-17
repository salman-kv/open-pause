# Open Pause â€” Test report (Android MVP, basic level)

Date: 2026-12-15. Build: debug APK. **Environment: Android emulator only** (`OpenPause_API36`, Android 16 / API 36, x86_64, Pixel 6a profile). **No physical device and no iOS testing yet.** Emulator timings are indicative, not representative of phones.

## What was tested and the result

| # | Check | Result |
|---|---|---|
| 1 | `flutter analyze`, `flutter test` (3 widget tests, fake platform) | Pass |
| 2 | App builds and installs; app label / package = Open Pause / `com.openpause.open_pause` | Pass |
| 3 | Permission screen explains each permission; Usage Access deep link opens Open Pause's own page | Pass |
| 4 | Granting Usage Access in system Settings â†’ card turns green on return (auto refresh on resume) | Pass |
| 5 | "Display over other apps" opens the system list (Android 16 does not deep-link to the app entry); enabling works | Pass (extra tap for user) |
| 6 | Protection switch disabled until both permissions + â‰¥1 app are set | Pass |
| 7 | App picker: real icons, search, selection persisted natively | Pass |
| 8 | Foreground service starts, ongoing notification channel, survives leaving the app | Pass |
| 9 | Opening a selected app (Chrome) shows the native pause overlay with countdown, breathing circle, Go back, disabled Continue | Pass |
| 10 | Continue enabled only after countdown; tap reveals the app, `CONTINUED` logged | Pass |
| 11 | Grace window (60 s): reopening the app does not pause again | Pass |
| 12 | After grace expiry the pause returns | Pass |
| 13 | Go back â†’ home screen, overlay removed, `WENT_BACK` logged | Pass |
| 14 | Pressing Home while overlay shown dismisses it (`DISMISSED`) â€” 12 repeated cycles | Pass |
| 15 | Today stats in the UI match the event log | Pass |
| 16 | Protection OFF stops the service and persists the flag | Pass |

## Restart after reboot / update (added in step 2)

`RestartReceiver` handles `BOOT_COMPLETED` and `MY_PACKAGE_REPLACED`; it restarts the service only if protection was on and both permissions are still granted (otherwise it switches protection off).

| # | Check | Result |
|---|---|---|
| 17 | `adb reboot` with protection ON â†’ service running again without opening the app | Pass |
| 18 | After that reboot, opening Chrome shows the pause (first post-boot latency 333 ms: detect 160 + draw 134, cold system) | Pass |
| 19 | `adb install -r` (app update) with protection ON â†’ service restarts | Pass |
| 20 | `adb reboot` with protection OFF â†’ nothing starts, log says "skipped: protection was off" | Pass |
| 21 | Permission revoked while device was off â†’ receiver turns protection off | **Not tested** (code path only) |

Limits: Android never restarts an app the user has force-stopped until they open it again; some OEMs additionally block boot receivers for apps without "autostart" permission (Xiaomi, Oppo, Vivo etc.) â€” to be checked on real devices.

## Block Settings and pause styles (added in step 3)

- `NotPausable` (currently `com.android.settings`) is removed from the app picker and from the saved monitored set, so a stale entry can never count as protected. The picker shows a one-line note explaining why.
- Pause styles: **Breathing** (default), **Quiet countdown** (title + big number), **Ask my intent** (four choices; Continue stays locked until one is chosen, even after the countdown ends). The chosen reason is stored in the event log as `reason` on the `CONTINUED` event; it stays on the device.

| # | Check | Result |
|---|---|---|
| 22 | Searching "Settings" in the picker returns nothing; note is visible; home shows "2 selected" (Settings dropped from the old selection) | Pass |
| 23 | Quiet countdown shows on Chrome launch (first frame 259 ms, detect 227 ms) | Pass |
| 24 | Intent style: after the countdown, Continue reads "Choose one to continue"; tapping it does nothing (overlay stays) | Pass |
| 25 | Intent style: pick "Look something up" â†’ Continue unlocks â†’ overlay closes; log shows `CONTINUED` with `reason` | Pass |
| 26 | Switching back to Breathing renders the circle again (first frame 52 ms) | Pass |
| 27 | Widget tests: 4 pass (new test for style persistence); `flutter analyze` clean | Pass |

Not tested: the intent screen on small phones / large font sizes (four buttons plus two actions may need scrolling), and TalkBack labels on the new buttons.

## Real device: Samsung SM-E066B, Android 17 (added in step 4)

Finding: the AlfaPay UAT banking app holds `HIDE_OVERLAY_WINDOWS` and hides every third-party overlay about 7 s after opening, so the overlay-only pause vanished before Continue (user saw the pause "minimise"). Confirmed by `dumpsys package` (permission granted) and by the overlay window staying attached but invisible.

Fix: the overlay still shows first (fast frame, fallback), then the same pause views move into `PauseActivity` (own task, excluded from Recents, shown over lock screen). An activity cannot be hidden by `setHideOverlayWindows`.

| # | Check (real phone, AlfaPay UAT, Breathing style) | Result |
|---|---|---|
| 28 | Pause stays on screen past 17 s; AlfaPay no longer hides it | Pass |
| 29 | Continue after countdown â†’ AlfaPay shown, `CONTINUED` logged, no PauseActivity left | Pass |
| 30 | Go back â†’ launcher, `WENT_BACK` logged, no PauseActivity left | Pass |
| 31 | System Back key on the pause = Go back (`WENT_BACK`) | Pass |
| 32 | Home key on the pause â†’ launcher, `DISMISSED`, activity finished | Pass |
| 33 | `adb install -r` (update) with protection on â†’ service restarted by itself on the phone | Pass |
| 34 | First overlay frame on phone, cold AlfaPay launch: 437 ms (detect 126, draw 246) | Measured; slower than emulator, to be investigated |

Not tested: other banking apps, screen-off/lock-screen behaviour, Android versions below 14 (background-launch rules differ), Intent style on the phone.

## Pause activities as modules (added in step 5)

`OverlayController` now owns only the shell (title, countdown, Go back, Continue, overlay-to-activity hand-over). Each style is a `PauseModule` in `PauseModules.kt`: Breathing, Quiet, Intent (refactored, same behaviour), plus new Box breathing, Time check, Hold to continue, Quote and My alternative.

| # | Check (Samsung SM-E066B, Android 17, AlfaPay UAT) | Result |
|---|---|---|
| 35 | All 8 styles appear in the full-screen pause (style logged per pause); no PauseActivity left behind after Back | Pass |
| 36 | Box breathing, Time check, Hold, Quote, My alternative render correctly (screenshots checked) | Pass |
| 37 | Hold: a 1.2 s press does not unlock; a 3.6 s press unlocks; Continue opens AlfaPay; `CONTINUED` logged | Pass |
| 38 | Ask my intent still gates Continue; locked Continue ignored; chosen reason stored (`"reason":"Look something up"`) | Pass |
| 39 | Time check count matches the event log (3 = earlier 1 + the two pauses of that test) and shows usage minutes | Pass |
| 40 | Home screen lists the 8 styles with a one-line help text; "My alternative" shows a text field; 5 widget tests pass, analyze clean | Pass |

Finding (not fixed): **cold-starting AlfaPay makes detection ~1 s late.** Warm launches: first frame about 300 ms after the OS resume event (detect ~100 ms). Cold launches after force-stop: ~1.0â€“1.4 s, with detect_ms ~900â€“1190 ms, so the app is visible for about a second before the pause covers it. A higher-priority poll thread made no difference (tried and reverted), so the delay is probably the OS publishing the usage event late while the heavy app starts. An Accessibility-based "fast mode" (already a planned optional extra) is the known way to remove it.

Not tested: Quiet and Breathing on the phone after the refactor beyond rendering/logging; rotation, large fonts, TalkBack on the new screens; the Time check usage query cost (adds a usage-stats read before the pause draws, only for that style); emulator regression run.

## Latency (OS "app resumed" event â†’ first overlay frame drawn)

12 consecutive launches of Chrome, emulator, debug build, 250 ms poll interval:

| min | median | max |
|---|---|---|
| 41 ms | 93 ms | 216 ms |

Breakdown: detection delay (poll) 4â€“171 ms; drawing the pre-built overlay 9â€“50 ms. Expect the target app to be visible for roughly this long before the pause covers it. **Must be re-measured on real devices** (Pixel, Samsung, Xiaomi, OnePlus), including with battery saver on.

## Bugs found by testing and fixed

1. **Overlay dismissed by system dialogs.** An app's own permission prompt (e.g. YouTube's notification prompt, hosted by `permissioncontroller`) was treated as "user left", dismissing the pause 1 s after it appeared. Fix: only launcher-visible apps and the home launcher count as "real" foreground apps; transient system UI is ignored.
2. **Overlay left a strip over the nav bar** â€” fixed with `fitInsetsTypes = 0` (API 30+).

## Platform limitations observed (not bugs)

- **The Settings app hides all third-party overlays** (WindowManager: `mForceHideNonSystemOverlayWindow=true`). Apps that opt in the same way (some banking, password-manager and security screens) cannot be paused by an overlay approach. Document in-app; do not allow selecting Settings as a "distracting app" in the picker.
- First launch after a cold boot / `force-stop` takes tens of seconds on the debug emulator build (JIT); not an issue for release builds but should be re-checked.
- The target app is briefly visible before the pause (see latency). This is inherent to the UsageStats-polling approach.

## Not tested yet (known gaps)

- Real devices of any kind; OEM battery killers; battery drain over hours.
- Service restart after the system kills the process under memory pressure (START_STICKY path) and after OEM autostart blocking.
- Screen-off/on behaviour, multi-window/split-screen, picture-in-picture, rotation, work profile, multiple users.
- Overlay + TalkBack / accessibility, large font sizes, localisation, dark mode of the pause screen.
- Back-key on the overlay, notification permission flow (POST_NOTIFICATIONS grant).
- Android 17 behaviour and Play Console declarations for `specialUse` foreground service.
- Everything on iOS.


## iOS (written 2026-12-15, not run on a device)

41. Dart pause screens for all 8 styles: widget tests pass (countdown gating, intent gating,
    hold 1 s vs 3 s press, time check count, box phases, quote, queued pause covers the app and
    reports back, Android never shows a queued pause, iOS apps screen).
42. Swift (store, channel, App Intent, 3 extensions): NOT compiled, NOT run. Needs a Mac, iPhone
    and Xcode. See `ios/IOS_SETUP.md`.

## UI redesign, theming, random styles (2026-12-15)

43. Widget tests (21 total, all pass): multi-select styles, last style cannot be removed, Shuffle
    all / Just one, preview opens the pause screen, theme mode / accent / pause background saved,
    custom hue slider, signed ARGB from native read back correctly. `flutter analyze` clean.
44. Emulator (Android 16): new Home / Styles / Appearance screens render; Rose accent re-themes the
    whole app; the native pause screen uses the chosen accent and tinted background.
45. Random mix on the emulator: Breathing + Box + Quiet + Hold selected, 10 Chrome launches gave
    hold > breathing > quiet > breathing > quiet > hold > breathing > box > quiet > hold: all four
    appear, and none repeats back to back.
46. Not tested: Samsung phone (not connected), light pause backgrounds (only dark ones exist),
    TalkBack labels, large fonts, and all the iOS Swift (still uncompiled).
### Real device re-run after the UI redesign (Samsung SM-E066B, Android 17, 2026-12-16)

47. **New UI on the phone.** Home, Styles and Appearance render correctly at 720x1600. Selecting Box breathing, Quiet countdown and Hold to continue saved `pauseStyles=breathing,box,quiet,hold`. Purple accent saved as `accentColor=-8627009` and the background as `tinted`. The whole app re-themed.
48. **Native pause uses the theme.** AlfaPay UAT showed Hold to continue and Box breathing with the purple accent, a dark purple-tinted background and a light-purple Go back button. Chrome is not a selected app and showed no pause, as expected.
49. **Random mix and speed.** Eight cold launches (force-stopped each time) gave: hold, breathing, box, quiet, hold, quiet, box, breathing. All four styles appeared and none repeated back to back. Five warm launches gave: hold, box, breathing, hold, box. First frame after the OS event: cold 689-1206 ms (detection 509-1079 ms), warm 264-360 ms (detection 96-195 ms). The cold-start delay is the known open issue; the Accessibility fast mode is not built.
   - After the runs the launcher held focus; the only PauseActivity reference left was a finished transition record, not a visible screen.
   - Not tested here: light pause backgrounds, TalkBack, large fonts, battery drain, intent style.

### Mindful theme, photo backgrounds, new animations (Flutter side, 2026-12-16)

These are widget tests and `flutter analyze` only. Nothing here was run on a device, and the
Swift changes are still uncompiled.

50. **38 widget tests pass, analyze is clean.** New or changed: defaults (lavender accent, black,
    dark), pause-length slider and caption, Shuffle all now 10 styles, layout switch, stats switch,
    breathing pace, haptics, reduce motion, photo choose / dim / blur / remove, cancelled gallery.
51. **Pause screen.** Card and full layouts; stats row shows usage only when the platform reports
    minutes; progress bar fills with the countdown; photo background shows a scrim at the chosen
    darkness; reduce motion leaves no scheduled frames; with motion on the orb keeps animating.
52. **New styles.** Look away waits a fixed 20 s; Tiny challenge: a wrong answer gives a new sum, a
    right answer unlocks Continue; Hold needs a full 3 s press; calm pace breathes out for 6 s.
53. **Fixed on the way.** The quote's curly quotation marks were garbled in the old Dart screen;
    they are now proper characters and tested.
54. **Not tested:** real photos on a device, the blur's cost on a phone, TalkBack labels, large
    fonts, and the iOS Swift (`setBackgroundImage` copies into the App Group container).

### Real device: new Android pause screen, photo background, Poppins (Samsung SM-E066B, Android 17, 2026-12-16)

55. **New native pause card on AlfaPay UAT.** Black backdrop, dark rounded card with a thin border,
    title, calm subtitle, animation, thin progress bar, "Today's usage / Opens today" row, near-white
    "Go back" pill and an outlined "Continue" pill that fills with the countdown. Text is Poppins
    (bundled), vertically aligned, nothing truncated ("Continue to AlfaPay-uat" fits).
56. **Styles seen on the phone:** Breathing (orb), Box breathing (travelling light), Quiet countdown
    (draining ring), Hold to continue, My alternative, Time check (count-up and dots), Look away
    (drifting rings), Tiny challenge. All ten were selected at once and the mix rotated through them
    (14 launches: quote, challenge, quiet, timecheck, quiet, breathing, box, quiet, breathing,
    alternative, hold, quiet, lookaway, box).
57. **Tiny challenge end to end.** A wrong answer turns red and gives a new sum; Continue stays on
    "Solve it to continue". The right answer unlocks "Continue to AlfaPay-uat", tapping it opens
    AlfaPay and logs CONTINUED.
58. **Photo background.** Picked a picture through the system photo picker; the app copied it to
    app storage (`pause_bg_<time>.jpg`), the Photo tile shows it, and the real pause screen draws it
    behind a dark scrim. The card is slightly see-through over a photo, opaque otherwise.
59. **Startup.** The app now reads the saved settings before the first frame, so it opens in the
    saved theme and accent with no flash of the default look (cold start 4.4 s on a debug build).
60. **Fixed after seeing it on the phone:** the countdown number was hard to read on the pale lilac
    orb and square (darker gradient and a soft shadow); Look away's hint text overlapped the outer
    ring (rings now stop above the hint); style descriptions were cut off (three lines allowed).
61. **Latency with the new screen.** First frame after the OS reported the app opening: cold start
    1.0-1.2 s, of which 0.9-1.0 s is Android reporting the launch late and only 70-120 ms is our
    view being added and drawn. Same cold-start gap as before the redesign; the new screen did not
    make it slower.
62. **Not tested on the phone:** full-screen layout, haptics, reduce motion, TalkBack, large fonts,
    light pause backgrounds, the "Ask my intent" screen in the new design, battery over a day.


### Photo size: full-screen editor with pinch zoom and drag (2026-12-16)

The first version used zoom and pan sliders; they were replaced by a full-screen editor.

63. **Settings.** Keys `imageFit` (fill / fit / stretch / custom), `imageZoom` (100-300 %), `imageX`,
    `imageY` (-100..100: -100 = left / top edge, 100 = right / bottom edge) on Android, in Dart and in
    the Swift store (Swift uncompiled). Default: Fill, no zoom, centred.
64. **Appearance tab.** With a photo chosen, a small phone-shaped card shows the photo with its current
    framing and the text "Fill", "Fit", "Stretch" or "Custom, 2.2x". Tapping it opens the editor. The
    old chips and sliders are gone.
65. **Editor (`photo_framing_screen.dart`).** The photo fills the whole screen. Two fingers pinch to zoom
    (1x-3x), one finger drags it; the part of the picture under your fingers stays under them while you
    pinch, and the picture can never be pulled off the screen edge. Touching it switches Fill / Fit /
    Stretch to a custom framing starting from Fill. Fill, Fit and Stretch are one tap. A faint outline
    shows where the pause card sits. Cancel changes nothing; Done saves. Shown unblurred and a little
    darker than set, so it is easy to place.
66. **Widget tests (40 pass, analyze clean).** Open from the card, Fit then Done saved; two-finger
    pinch saved custom with zoom above 150 %; one-finger drag moved the pan the right way; Cancel left
    everything unchanged; Fill reset zoom and pan; the old sliders are not shown.
67. **Samsung SM-E066B, real device.** Tapping the card opens the editor full screen. Fit + Done saved
    `imageFit=fit`. With zoom 2.2x the picture follows a one-finger drag; Done saved `custom, 220,
    x=100, y=100`, the card then read "Custom, 2.2x", and the real pause screen on AlfaPay showed the
    same bottom-right framing.
68. **Not tested on the phone:** the two-finger pinch itself (adb can only send one finger, so the
    pinch is covered by the widget test only), Fit or Custom together with Soft blur, Full screen
    layout with a photo, and a landscape photo. On a phone with a camera photo the picker re-encodes
    the picture, so its orientation should be correct; not checked with a rotated photo.

## Speed, battery and the top bar (2026-12-16, Samsung SM-E066B, Android 17)

69. **Why the pause shows after the app's splash.** Not Flutter: the pause path is 100% native Kotlin and Flutter is not running when it shows. Three cold AlfaPay launches (logcat timeline, ms after launch): the system draws the app's own splash at +65-82; Android only marks the app resumed at +190-235 and UsageStats stamps it +200-245; the old 250 ms poll noticed it +374-501; our window was added +430-550 and drawn +533-618. So about 200 ms is an Android floor for any UsageStats-based design; the rest was our poll lag (avg ~125 ms), addView (~50 ms) and first frame (~90-150 ms).
70. **Faster detection.** Adaptive poll: 100 ms while the home screen is in front (where apps get opened), 200 ms normally, 400 ms after 20 s of no change, 800 ms while locked. The query now only asks for events since the last one (not a fixed 2.5 s window), reuses one Event object and a small ring instead of building strings, and caches the "is this a real app" package lookups. The full-screen activity launch now happens after the first frame, and the card appears at once instead of fading in. Debug build, 6 cold launches: first frame +293-377 ms after launch (was +533-618), detect lag 1-96 ms (was 151-256). Release build, 4 cold launches: 72-128 ms from the OS event to first frame, detect lag 24-72 ms.
71. **Battery.** The poll loop now stops completely when the screen turns off (before, it kept re-posting itself) and restarts on screen on / unlock. Watcher thread CPU over 60 s: before (250 ms poll, debug) 1.2 % of one core; after, debug 3.35 % on the home screen (100 ms poll) and 1.1 % elsewhere; release 1.8 % on the home screen and 0.5 % with another app idle. The home-screen rate is higher on purpose (it buys the faster pause); the cost is small and only while the screen is on. Debug builds are slower than release, so release numbers are the realistic ones. NOT measured: real battery percentage over hours, screen-off cost (stopped by design, not tested by locking the phone), Samsung battery manager behaviour.
72. **Memory.** The Flutter screen now closes itself 45 s after it leaves the foreground (settings are stored natively, so nothing is lost), so the Flutter engine does not stay resident while only the watcher runs. Process PSS with the UI closed: 173 MB (debug, before) vs 80 MB (release, after); part of that gap is debug vs release, so the pure effect of the auto-close is not isolated. dumpsys still listed two MainActivity records, so treat the saving as partly unverified.
73. **Top progress bar removed** from the native pause card and from the Flutter pause screen (it only appeared in styles with a countdown). The Continue button's left-to-right fill is the only countdown indicator now. Flutter test replaced: no `pauseProgress` / `LinearProgressIndicator`, the countdown runs on the Continue button and then unlocks. `flutter analyze` clean, 40 tests pass. Release build confirmed pausing AlfaPay on the phone, and the pause activity was on top.

74. **Today's usage under the app name; opens count removed (2026-12-16).** The usage block ("Today's usage" and a large value) is now centred directly under the app name on the pause card, native and Flutter. The "Opens today" row is gone from the pause screen; only the Time check style still shows its own count. When usage is unknown (iOS) nothing is shown. Real phone: AlfaPay pause showed "AlfaPay-uat / Today's usage / 18 mins / Look away". New widget test checks the order name, usage, title and that no opens text appears. `flutter analyze` clean, 40 tests pass.
75. **Quieter service notification.** The text "Watching 2 app(s)" is gone: it now reads just "Open Pause", with no time, hidden on the lock screen, on a new channel ("protection_quiet", minimum importance, no badge) and a plain pause-bars status icon instead of the alarm-clock one. Android still requires some notification while a background service runs, so it cannot be removed completely. Samsung reported it as importance LOW, not MIN, so it still shows in the shade. Users can switch the channel off in system settings; the watcher keeps running. A tool note: after `adb install -r` plus `am force-stop`, protection stays off until the app is opened fresh (`am start -S`); this is normal Android behaviour, not a bug.

76. **Breathing like the reference (2026-12-16).** Breathing and Box breathing now use two soft rounded shapes that trade places: a pale shape (accent lightened) holds the words and rises and grows while breathing in; a dark translucent shape sinks and shrinks and thins out as they cross; on the way out they come back. Everything eases slowly (pace setting still applies), the words fade out then in without overlapping, and the guidance sits inside the pale shape. Box breathing keeps its 4 + 4 + 4 + 4 s rhythm: shapes up on "in", stay up on the first "hold", down on "out", stay down on the second "hold". The old orb and moving-light square are no longer used (their classes are still in the code, unused). Phone: frames of breathing show the pale shape low with "Breathe in", then high with "Breathe out" while the dark one sinks; box breathing shows "Hold" with the pale shape at the top, over a photo background. Not changed: Quiet, Look away, Hold, Time check and the other styles keep their current animations.
77. **Usage capsule at the top.** Today's usage is now a black capsule at the very top of the pause screen, outside the card, like a phone's dynamic island: thin accent outline, glowing accent dot, "Today's usage" over the value ("18 mins"), and it grows out of a small capsule with a slight overshoot (plain, no animation with reduce motion). It stays hidden when stats are off or the usage is unknown (iOS). In the full-screen layout the content moves down to make room. Native and Flutter both; widget tests check the capsule is above the app name and near the top, and that a breathing frame sequence rises then falls. `flutter analyze` clean, 41 tests pass (one earlier run showed a single failing test that did not repeat in six further runs, cause not found). Release build re-checked on the phone: pause shows 70-118 ms after Android's launch event.

78. **Portrait photo showed sideways on the pause screen (fixed, 2026-12-16).** Cause: phone photos are often stored sideways with an EXIF orientation tag. Flutter's image widget (the app's preview and the full-screen editor) applies it, but the Android pause screen decodes with BitmapFactory, which ignores it, so a portrait photo came out turned 90 degrees (a person lying sideways). Fix: after decoding, `OverlayController.upright()` reads the file's EXIF orientation and rotates or flips the pixels (all 8 orientation values). Real phone: the user's photo now shows upright, full portrait, behind the pause card. No automated test (needs a real EXIF photo); checked by eye on the Samsung. iOS uses UIImage, which already respects orientation, but that code is still uncompiled.

79. **Call someone, Do something you love, own quotes (2026-12-16, Samsung SM-E066B, Android 17).** Seeded two people, hobbies and one own quote. Call: AlfaPay launch showed "Call someone" with initial badges; tapping a person opened the Samsung dialer (`com.samsung.android.dialer`) and the log recorded `WENT_BACK reason=call`, with no name stored. Hobby: three hobby rows with emoji badges; tapping Drawing went Home and logged `hobby:Drawing`. Quote with "Only mine": showed "My own test quote." Not tested: pressing call (the user does that), TalkBack labels, large fonts.
80. **Real contacts.** "Add from contacts" opened the phone's own picker (`com.samsung.android.app.contacts ... ContactSelectionActivity`), which lists the real contacts. Picking Samsung Helpline added it with its real number. The app never holds the contacts permission, so it only ever sees the one entry picked.
81. **Hobbies with a name, a picture and ideas.** The old plain-name save format still loads. "Add your own" took a name plus a picture from the system photo picker; the picture is stored privately and shows as the round badge in the list and on the real pause screen. Removing a hobby's picture deleted its stored file (the files folder had no `hobby_` file left). Ideas list shows 18 extra suggestions that disappear once added. The edit sheet was moved clear of the system bar. 57 widget tests pass.
82. **Black splash (2026-12-16).** Splash is now black with the lavender app icon in light and dark phone modes (Android 12+ `windowSplashScreen*`, older versions a black launch drawable). Captured on the phone: black screen, lavender pause icon, then the app. Matching the app's own black means no white flash. If the user picks the Light app theme, the splash still starts black.
83. **Update restart.** Reinstalling over a running install (without force-stopping it) left protection running by itself. A force-stop right after install, such as `am start -S`, kills it; that is expected Android behaviour, not a bug.

84. **Forced permission setup (Android, 2026-12-17).** Until Usage access and Display over other apps are both on, the only screen is a setup guide with no back route: a title, a "0 of 2" progress bar, one card per permission (short line plus an info button that opens a popup with what it is for, what it does not do, and the exact taps), and a "Switch greyed out?" tile with the Restricted settings fix and an "Open App info" button. Continue is disabled until both are on. Verified on the Samsung SM-E066B (permissions denied with `appops`, then restored) and on a clean emulator install. Widget tests: onboarding_test.dart.
85. **Battery reminder.** Continue on the setup screen, and every app launch afterwards while battery is not unrestricted, show a popup with four warning points and "Allow unrestricted battery" / "Not now". On the Samsung the Allow button opened its Battery usage page (`AppBatteryUsageActivity`). It shows once per launch, and not again right after the setup screen already showed it.
86. **Choose apps.** With no apps chosen, the home screen opens "Apps to pause" by itself with an explanation banner. Switching protection on with no apps shows a snackbar, opens the same screen, and starts protection when you come back with an app chosen. Verified on the clean emulator (picker opened by itself) and in widget tests.
87. **New defaults.** A clean install starts with all 12 styles in the random mix ("Random mix of 12 styles") and the full-screen layout (the Appearance preview shows no card). Existing installs keep their saved choices. `call` and `hobby` still skip themselves until set up.
88. **Permission removed later.** The setup guide returns (widget test); native code still turns protection off and Flutter reports it.
89. Checks: `flutter analyze` clean, 66 widget tests pass. Not tested: the "Allow restricted settings" menu itself (needs an APK installed from a file manager; adb installs are not restricted), TalkBack, large fonts, iOS (the Swift `openAppInfo` is untested).

90. **Recents showed an "Open Pause" card on stock Android (Pixel 6, Android 17), fixed 2026-12-17.** Reproduced on the real Pixel with Amazon already running (warm start): the full-screen pause is its own task, and the Pixel launcher lists it as a card with a black preview while the pause is up. Opening Recents does not pause or "leave-hint" the visible activity on this Pixel, so no lifecycle callback can remove it in time. Fix: the full-screen activity is now used only for apps that hold `HIDE_OVERLAY_WINDOWS` / `HIDE_NON_SYSTEM_OVERLAY_WINDOWS` **and** look like money apps (package or label contains bank, pay, wallet, upi, finance, exchange, ...). Every other app, Amazon included, keeps the plain overlay, which is not a task. Also: the pause now ends with `finishAndRemoveTask()` (a plain `finish()` left the task in the list). Verified on the Pixel: warm Amazon launch, pause up (`OpenPauseOverlay`), Recents shows only Amazon, `dumpsys activity recents` lists no PauseActivity. Not changed: banking apps (AlfaPay) still use the activity, so they can still show a card in Recents on stock Android.
91. **Returning to the app from Recents skipped the pause (found and fixed on the Pixel).** On stock Android the app stays "resumed" under Recents, so going back produces no event for it, only the launcher pausing again. The watcher now remembers the app that was in front when the launcher came up and, when the launcher pauses with nothing else resumed (300 ms debounce, within 90 s), treats that app as freshly opened. Verified on the Pixel: Amazon pause, Recents, tap Amazon card, the pause came back (log: FOREGROUND launcher, then FOREGROUND amazon, then LATENCY). Also on user-left (activity path) the watcher forgets the foreground app so the next return counts as an open. Debounce means the pause for the returning app starts about 0.3 s late (os_event_to_first_frame 388 ms in this run).
92. **Usage capsule below the camera, verified on the real Pixel 6.** The capsule sits at y 160-275 px on the 1080x2400 screen, clearly under the punch-hole camera and status bar, in the full-screen pause. (Before this, checked on a punch-hole emulator.)
93. **Not verified:** the debounce could in theory show a brief extra pause for an app when the launcher pauses and a non-launchable system screen opens within 90 s of coming Home; I saw no case of this. AlfaPay on the Pixel and the Samsung were not re-tested after these changes. A first `flutter build apk --release` after an edit often fails once with "assembleRelease failed" and passes on a retry (C: is down to about 3 GB free).
94. **Package renamed to `com.openpause.app` (2026-12-17), before the first Play upload.** Android `namespace` / `applicationId`, the Kotlin package and folder (`kotlin/com/openpause/app/`) and the README paths changed; iOS bundle id and app group changed to `com.openpause.app` / `group.com.openpause.app` (iOS still uncompiled). Verified: release APK builds (48.8 MB) and `aapt2 dump badging` reports `package: name='com.openpause.app'`, launcher activity `com.openpause.app.MainActivity`; analyze clean, 66 tests pass. NOT run on a device yet. Earlier entries in this report use the old id `com.openpause.open_pause` in their commands and logs. The new id installs as a separate app: the old app and its settings stay on phones that have it.
95. **Battery step now opens the settings list, no special permission (2026-12-17).** Removed `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` from the manifest (Play restricts it) and `Permissions.openBattery` now opens `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` (fallback: this app's App info page). The setup card and battery popup now say "Open battery settings" and tell the user to find Open Pause and choose Unrestricted. Verified: `aapt2 dump permissions` on the new release APK lists no `IGNORE_BATTERY` entry; analyze clean, 66 tests pass; build installed on the Pixel. NOT yet verified on a device: tapping the button and seeing the list (the Pixel locked itself before I could test it).