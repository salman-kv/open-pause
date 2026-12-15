# Open Pause on iOS: Mac setup and test guide

**Status: the Swift code in `ios/` was written on Windows. It has never been compiled or run.**
Expect compile errors and API-shape fixes on the first build. The Dart side (pause screens,
channel contract, iOS apps screen) is tested with `flutter test`.

## What exists

| Path | Target(s) | Purpose |
|---|---|---|
| `Shared/SharedStore.swift` | all four | App Group store: config, event log, launch pass, pending pause, Screen Time selection, shield wording |
| `Runner/OpenPauseChannel.swift` | Runner | Implements the `openpause/platform` channel; Screen Time picker; applies the shield |
| `Runner/OpenPauseIntent.swift` | Runner | Shortcuts action "Pause before opening" (Route B) |
| `Runner/AppDelegate.swift` | Runner | Registers the channel |
| `Runner/Runner.entitlements` | Runner | Family Controls + App Group |
| `ShieldConfigurationExtension/` | its own | Text of Apple's shield (Route A) |
| `ShieldActionExtension/` | its own | Go back / Continue buttons (Route A) |
| `DeviceActivityMonitorExtension/` | its own | Puts the shield back after Continue |

Routes: **B** (Shortcuts, full pause screens, no Apple approval) and **A** (system shield, text
only, needs the Family Controls entitlement). See `PLAN.md` section 10.

## Prerequisites

- A Mac with a current Xcode (the intent code assumes iOS 26 / `supportedModes`).
- A real iPhone. The Simulator cannot run Screen Time features. Route B's Shortcuts automation
  also needs a real device.
- A paid Apple Developer account.
- **Family Controls (Development) works on your own devices immediately.** The Distribution
  entitlement needs Apple's approval: request it now at
  https://developer.apple.com/contact/request/family-controls-distribution (waits reported from
  days to 4+ weeks).

## Steps

1. `flutter pub get`, then `open ios/Runner.xcworkspace`.
2. **Add three Extension targets** (File > New > Target), with these templates and names:
   - Shield Configuration Extension: `ShieldConfigurationExtension`
   - Shield Action Extension: `ShieldActionExtension`
   - Device Activity Monitor Extension: `DeviceActivityMonitorExtension`

   Xcode generates its own source file and `Info.plist` for each. **Delete the generated ones
   and use the files already in this repo's folder of the same name** (Add Files, "Copy items"
   off), or paste the code over them. The `Info.plist` files here already point at the right
   extension points and class names.
3. **Target Membership** for `Shared/SharedStore.swift`: tick Runner and all three extensions.
   `OpenPauseIntent.swift` and `OpenPauseChannel.swift`: Runner only.
4. **Capabilities** on Runner and each extension:
   - App Groups: `group.com.openpause.openPause` (change both here and in
     `OpenPauseGroup.id` in `SharedStore.swift` if you use another id).
   - Family Controls.
   Set the matching `.entitlements` file under Build Settings > Code Signing Entitlements.
5. Bundle ids: Runner `com.openpause.openPause`; extensions `com.openpause.openPause.<TargetName>`.
6. Deployment target: iOS 16 or later (FamilyControls individual authorization); the Shortcuts
   intent is marked `@available(iOS 26.0, *)`.
7. Run on the iPhone: `flutter run -d <iPhone>`.

## Spike checklist (do these first, they decide the design)

Route B (Shortcuts):
- [ ] Shortcuts > Automation > New > App > Is Opened > pick Instagram > action "Pause before
      opening" (app = Instagram) > Run Immediately, Notify When Run off.
- [ ] Open Instagram: does Open Pause come to the foreground with the pause screen? How long
      does the target app show first (flash)?
- [ ] Tap Continue: does Instagram open, and does the automation run **once, not loop**? If it
      loops, adjust `supportedModes` / `continueInForeground` in `OpenPauseIntent.swift`.
- [ ] Do all eight styles work, including hold and intent?
- [ ] Does the pass stop a second pause inside the grace window?
- [ ] After Go back, where does the user end up?
- [ ] Is a URL scheme in `KnownApp.scheme` correct for each app? Fix wrong ones.

Route A (Screen Time shield):
- [ ] Apps to pause > Choose apps: does Apple's picker show, and does the count update?
- [ ] Protection switch on: is the shield shown when a picked app opens, with our text?
- [ ] Go back lands on the Home Screen. Continue: does the app open, and does it get shielded
      again after about 15 minutes (monitor extension)?
- [ ] Does `intervalDidEnd` fire? If not, only the app-start backstop re-shields.

Route C (hybrid, not written): can the shield's Continue post a notification that opens the
app? Apple reportedly rejected one app for opening the host app from a shield (guideline 2.5.1),
so check before building it.

## Known gaps in this code

- No `Pods`/target wiring: Xcode project edits (`project.pbxproj`) must be done in Xcode.
- "Minutes in the app" for the time check is not available on iOS.
- The shield's open count is approximate (the system can request the configuration repeatedly).
- Grace on Route A is at least 15 minutes.
- Go back on Route B cannot send the user to the Home Screen.
- The Screen Time selection is global: per-app styles are not possible on Route A.
