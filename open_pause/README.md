# Open Pause

Adds a short, intentional pause before the apps you choose. Flutter UI + native Kotlin enforcement on Android (native Swift Screen Time extensions planned for iOS).

See `../PLAN.md` for the technical plan and `TEST_REPORT.md` for what has been verified.

## Run (Android)

```powershell
flutter pub get
flutter run            # emulator or device
flutter test           # widget tests
flutter analyze
```

On first run grant **Usage access** and **Display over other apps** from the Permissions screen, choose apps, and switch protection on.

Logs: `adb logcat -s OpenPause:I` prints a `LATENCY` line each time the pause is shown.

## Layout

- `lib/core/platform/` — `PausePlatformService` contract + MethodChannel implementation (`openpause/platform`)
- `lib/core/state/` — `AppController`
- `lib/features/` — home, permissions, apps
- `android/app/src/main/kotlin/com/openpause/open_pause/` — `ProtectionService`, `UsageObserver`, `OverlayController`, storage, permissions, plugin
