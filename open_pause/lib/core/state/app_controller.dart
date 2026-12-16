import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/pause_platform_service.dart';

/// Single source of truth for UI state. Talks only to [PausePlatformService].
class AppController extends ChangeNotifier {
  /// [pollPendingPause] defaults to "only on iOS", where the Shortcuts App Intent queues pauses.
  AppController(this._platform, {bool? pollPendingPause})
    : _pollPendingPause =
          pollPendingPause ?? defaultTargetPlatform == TargetPlatform.iOS;

  final PausePlatformService _platform;
  final bool _pollPendingPause;

  /// iOS: a pause waiting to be shown full-screen over the app. Null otherwise.
  PauseRequest? pendingPause;

  /// Asks the native side whether the App Intent queued a pause. Cheap; call on start and resume.
  Future<void> checkPendingPause() async {
    if (!_pollPendingPause || pendingPause != null) return;
    try {
      final p = await _platform.getPendingPause();
      if (p != null) {
        pendingPause = p;
        notifyListeners();
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
  }

  Future<void> finishPause({required bool continued, String? reason}) async {
    final p = pendingPause;
    if (p == null) return;
    pendingPause = null;
    notifyListeners();
    try {
      await _platform.completePause(
        pkg: p.pkg,
        outcome: continued ? 'continued' : 'wentBack',
        reason: reason,
      );
    } on PlatformException catch (e) {
      error = e.message;
    }
    await refresh();
  }

  /// iOS: open Apple's Screen Time picker, then refresh the selected count.
  Future<void> pickScreenTimeApps() async {
    try {
      await _platform.pickApps();
    } on PlatformException catch (e) {
      error = e.message;
    }
    await refresh();
  }

  PermissionStatus? permissions;
  PauseConfig? config;
  TodayStats stats = const TodayStats(shown: 0, continued: 0, wentBack: 0);
  List<InstalledApp> apps = const [];
  bool protectionRunning = false;
  bool loadingApps = false;
  String? error;

  Future<void> init() async {
    await refresh();
    await loadApps();
    await checkPendingPause();
  }

  /// Re-reads everything cheap. Call on app resume (the user may have just changed a permission).
  Future<void> refresh() async {
    try {
      permissions = await _platform.getPermissionStatus();
      config = await _platform.getConfig();
      protectionRunning = await _platform.isProtectionRunning();
      stats = await _platform.getTodayStats();

      // If the OS revoked a permission while protection was on, turn it off honestly.
      if (protectionRunning && !(permissions?.requiredGranted ?? false)) {
        await _platform.stopProtection();
        protectionRunning = false;
        error = 'Protection was turned off because a permission was removed.';
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> loadApps() async {
    loadingApps = true;
    notifyListeners();
    try {
      apps = await _platform.getInstalledApps();
    } on PlatformException catch (e) {
      error = e.message;
    }
    loadingApps = false;
    notifyListeners();
  }

  Future<void> toggleApp(String pkg, bool on) async {
    final next = {...?config?.monitored};
    on ? next.add(pkg) : next.remove(pkg);
    config = await _platform.saveConfig(monitored: next);
    notifyListeners();
  }

  Future<void> setPauseSeconds(int s) async {
    config = await _platform.saveConfig(pauseSeconds: s);
    notifyListeners();
  }

  Future<void> setAlternativeText(String text) async {
    config = await _platform.saveConfig(alternativeText: text);
    notifyListeners();
  }

  Future<void> setPauseStyle(String style) async {
    config = await _platform.saveConfig(pauseStyle: style);
    notifyListeners();
  }

  /// Pick the styles to rotate through. At least one stays selected.
  Future<void> setPauseStyles(List<String> styles) async {
    if (styles.isEmpty) return;
    config = await _platform.saveConfig(pauseStyles: styles);
    notifyListeners();
  }

  /// Adds or removes one style; the last remaining style cannot be removed.
  Future<void> toggleStyle(String id) async {
    final now = [...?config?.pauseStyles];
    if (now.contains(id)) {
      if (now.length == 1) return;
      now.remove(id);
    } else {
      now.add(id);
    }
    await setPauseStyles(now);
  }

  Future<void> setAccent(int argb) async {
    config = await _platform.saveConfig(accentColor: argb);
    notifyListeners();
  }

  Future<void> setPauseBackground(String bg) async {
    config = await _platform.saveConfig(pauseBackground: bg);
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    config = await _platform.saveConfig(themeMode: mode);
    notifyListeners();
  }

  Future<void> setGraceSeconds(int s) async {
    config = await _platform.saveConfig(graceSeconds: s);
    notifyListeners();
  }

  Future<void> setProtection(bool on) async {
    error = null;
    try {
      if (on) {
        await _platform.startProtection();
      } else {
        await _platform.stopProtection();
      }
    } on PlatformException catch (e) {
      error = e.message;
    }
    await refresh();
  }

  Future<void> clearData() async {
    await _platform.clearData();
    await refresh();
  }

  PermissionsActions get actions => PermissionsActions(_platform);
}

class PermissionsActions {
  PermissionsActions(this._p);
  final PausePlatformService _p;
  Future<void> usage() => _p.openUsageAccessSettings();
  Future<void> overlay() => _p.openOverlaySettings();
  Future<void> battery() => _p.openBatterySettings();
  Future<void> notifications() => _p.requestNotifications();
}
