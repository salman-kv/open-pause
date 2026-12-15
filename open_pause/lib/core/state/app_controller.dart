import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/pause_platform_service.dart';

/// Single source of truth for UI state. Talks only to [PausePlatformService].
class AppController extends ChangeNotifier {
  AppController(this._platform);

  final PausePlatformService _platform;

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
