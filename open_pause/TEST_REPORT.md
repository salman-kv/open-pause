# Open Pause — Test report (Android MVP, basic level)

Date: 2026-12-15. Build: debug APK. **Environment: Android emulator only** (`OpenPause_API36`, Android 16 / API 36, x86_64, Pixel 6a profile). **No physical device and no iOS testing yet.** Emulator timings are indicative, not representative of phones.

## What was tested and the result

| # | Check | Result |
|---|---|---|
| 1 | `flutter analyze`, `flutter test` (3 widget tests, fake platform) | Pass |
| 2 | App builds and installs; app label / package = Open Pause / `com.openpause.open_pause` | Pass |
| 3 | Permission screen explains each permission; Usage Access deep link opens Open Pause's own page | Pass |
| 4 | Granting Usage Access in system Settings → card turns green on return (auto refresh on resume) | Pass |
| 5 | "Display over other apps" opens the system list (Android 16 does not deep-link to the app entry); enabling works | Pass (extra tap for user) |
| 6 | Protection switch disabled until both permissions + ≥1 app are set | Pass |
| 7 | App picker: real icons, search, selection persisted natively | Pass |
| 8 | Foreground service starts, ongoing notification channel, survives leaving the app | Pass |
| 9 | Opening a selected app (Chrome) shows the native pause overlay with countdown, breathing circle, Go back, disabled Continue | Pass |
| 10 | Continue enabled only after countdown; tap reveals the app, `CONTINUED` logged | Pass |
| 11 | Grace window (60 s): reopening the app does not pause again | Pass |
| 12 | After grace expiry the pause returns | Pass |
| 13 | Go back → home screen, overlay removed, `WENT_BACK` logged | Pass |
| 14 | Pressing Home while overlay shown dismisses it (`DISMISSED`) — 12 repeated cycles | Pass |
| 15 | Today stats in the UI match the event log | Pass |
| 16 | Protection OFF stops the service and persists the flag | Pass |

## Restart after reboot / update (added in step 2)

`RestartReceiver` handles `BOOT_COMPLETED` and `MY_PACKAGE_REPLACED`; it restarts the service only if protection was on and both permissions are still granted (otherwise it switches protection off).

| # | Check | Result |
|---|---|---|
| 17 | `adb reboot` with protection ON → service running again without opening the app | Pass |
| 18 | After that reboot, opening Chrome shows the pause (first post-boot latency 333 ms: detect 160 + draw 134, cold system) | Pass |
| 19 | `adb install -r` (app update) with protection ON → service restarts | Pass |
| 20 | `adb reboot` with protection OFF → nothing starts, log says "skipped: protection was off" | Pass |
| 21 | Permission revoked while device was off → receiver turns protection off | **Not tested** (code path only) |

Limits: Android never restarts an app the user has force-stopped until they open it again; some OEMs additionally block boot receivers for apps without "autostart" permission (Xiaomi, Oppo, Vivo etc.) — to be checked on real devices.

## Block Settings and pause styles (added in step 3)

- `NotPausable` (currently `com.android.settings`) is removed from the app picker and from the saved monitored set, so a stale entry can never count as protected. The picker shows a one-line note explaining why.
- Pause styles: **Breathing** (default), **Quiet countdown** (title + big number), **Ask my intent** (four choices; Continue stays locked until one is chosen, even after the countdown ends). The chosen reason is stored in the event log as `reason` on the `CONTINUED` event; it stays on the device.

| # | Check | Result |
|---|---|---|
| 22 | Searching "Settings" in the picker returns nothing; note is visible; home shows "2 selected" (Settings dropped from the old selection) | Pass |
| 23 | Quiet countdown shows on Chrome launch (first frame 259 ms, detect 227 ms) | Pass |
| 24 | Intent style: after the countdown, Continue reads "Choose one to continue"; tapping it does nothing (overlay stays) | Pass |
| 25 | Intent style: pick "Look something up" → Continue unlocks → overlay closes; log shows `CONTINUED` with `reason` | Pass |
| 26 | Switching back to Breathing renders the circle again (first frame 52 ms) | Pass |
| 27 | Widget tests: 4 pass (new test for style persistence); `flutter analyze` clean | Pass |

Not tested: the intent screen on small phones / large font sizes (four buttons plus two actions may need scrolling), and TalkBack labels on the new buttons.

## Real device: Samsung SM-E066B, Android 17 (added in step 4)

Finding: the AlfaPay UAT banking app holds `HIDE_OVERLAY_WINDOWS` and hides every third-party overlay about 7 s after opening, so the overlay-only pause vanished before Continue (user saw the pause "minimise"). Confirmed by `dumpsys package` (permission granted) and by the overlay window staying attached but invisible.

Fix: the overlay still shows first (fast frame, fallback), then the same pause views move into `PauseActivity` (own task, excluded from Recents, shown over lock screen). An activity cannot be hidden by `setHideOverlayWindows`.

| # | Check (real phone, AlfaPay UAT, Breathing style) | Result |
|---|---|---|
| 28 | Pause stays on screen past 17 s; AlfaPay no longer hides it | Pass |
| 29 | Continue after countdown → AlfaPay shown, `CONTINUED` logged, no PauseActivity left | Pass |
| 30 | Go back → launcher, `WENT_BACK` logged, no PauseActivity left | Pass |
| 31 | System Back key on the pause = Go back (`WENT_BACK`) | Pass |
| 32 | Home key on the pause → launcher, `DISMISSED`, activity finished | Pass |
| 33 | `adb install -r` (update) with protection on → service restarted by itself on the phone | Pass |
| 34 | First overlay frame on phone, cold AlfaPay launch: 437 ms (detect 126, draw 246) | Measured; slower than emulator, to be investigated |

Not tested: other banking apps, screen-off/lock-screen behaviour, Android versions below 14 (background-launch rules differ), Intent style on the phone.

## Latency (OS "app resumed" event → first overlay frame drawn)

12 consecutive launches of Chrome, emulator, debug build, 250 ms poll interval:

| min | median | max |
|---|---|---|
| 41 ms | 93 ms | 216 ms |

Breakdown: detection delay (poll) 4–171 ms; drawing the pre-built overlay 9–50 ms. Expect the target app to be visible for roughly this long before the pause covers it. **Must be re-measured on real devices** (Pixel, Samsung, Xiaomi, OnePlus), including with battery saver on.

## Bugs found by testing and fixed

1. **Overlay dismissed by system dialogs.** An app's own permission prompt (e.g. YouTube's notification prompt, hosted by `permissioncontroller`) was treated as "user left", dismissing the pause 1 s after it appeared. Fix: only launcher-visible apps and the home launcher count as "real" foreground apps; transient system UI is ignored.
2. **Overlay left a strip over the nav bar** — fixed with `fitInsetsTypes = 0` (API 30+).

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
