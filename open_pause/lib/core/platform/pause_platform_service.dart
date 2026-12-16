import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Which system permissions the user has granted (Android).
class PermissionStatus {
  const PermissionStatus({
    required this.usageAccess,
    required this.overlay,
    required this.notifications,
    required this.batteryUnrestricted,
  });

  final bool usageAccess;
  final bool overlay;
  final bool notifications;
  final bool batteryUnrestricted;

  /// Minimum needed for protection to work. On iOS nothing is required up front: the Shortcuts
  /// route needs no permission and Screen Time access is asked for when the shield is used.
  bool get requiredGranted => defaultTargetPlatform == TargetPlatform.iOS
      ? true
      : usageAccess && overlay;

  factory PermissionStatus.fromMap(Map<dynamic, dynamic> m) => PermissionStatus(
    usageAccess: m['usageAccess'] == true,
    overlay: m['overlay'] == true,
    notifications: m['notifications'] == true,
    batteryUnrestricted: m['batteryUnrestricted'] == true,
  );
}

class InstalledApp {
  const InstalledApp({
    required this.package,
    required this.label,
    required this.icon,
  });
  final String package;
  final String label;
  final Uint8List icon;
}

class PauseConfig {
  const PauseConfig({
    required this.monitored,
    required this.pauseSeconds,
    required this.graceSeconds,
    required this.protectionEnabled,
    this.pauseStyle = 'breathing',
    this.alternativeText = '',
    this.screenTimeSelected = 0,
    this.pauseStyles = const ['breathing'],
    this.accentColor = 0xFFCFCBF2,
    this.pauseBackground = 'black',
    this.themeMode = 'dark',
    this.breathPace = 'balanced',
    this.haptics = true,
    this.reduceMotion = false,
    this.pauseLayout = 'card',
    this.backgroundImage = '',
    this.imageDim = 55,
    this.imageBlur = true,
    this.imageFit = 'fill',
    this.imageZoom = 100,
    this.imageX = 0,
    this.imageY = 0,
    this.showStats = true,
  });

  /// 'card' (a centred dark card, like a dialog) or 'full' (the whole screen).
  final String pauseLayout;

  /// Path of the user's own background picture ('' = none). Used when [pauseBackground] is 'image'.
  final String backgroundImage;

  /// How much the picture is darkened so text stays readable, 0..90 percent.
  final int imageDim;

  /// Soften the picture.
  final bool imageBlur;

  /// How the picture fills the screen: 'fill', 'fit', 'stretch' or 'custom'.
  final String imageFit;

  /// Zoom for the 'custom' fit, 100..300 percent.
  final int imageZoom;

  /// Pan for the 'custom' fit, -100..100 (left..right and top..bottom).
  final int imageX;
  final int imageY;

  /// Show "Today's usage" and "Opens today" on the pause screen.
  final bool showStats;

  /// Breathing pace: balanced (4 s in, 4 s out), calm (4 in, 6 out) or deep (5 in, 5 out).
  final String breathPace;

  /// Soft vibration on breathing phase changes and when a hold or challenge completes.
  final bool haptics;

  /// Calm static visuals instead of continuous motion.
  final bool reduceMotion;

  /// Styles to rotate through. More than one means a random one on each pause.
  final List<String> pauseStyles;

  /// Accent colour as an ARGB int, used by the app and the pause screen.
  final int accentColor;

  /// Pause screen background: navy, tinted or black.
  final String pauseBackground;

  /// App theme: system, light or dark.
  final String themeMode;

  /// iOS only: how many apps/categories were picked with Apple's Screen Time picker.
  final int screenTimeSelected;

  /// Apps the user has chosen to pause (Android packages; iOS Shortcuts app keys).
  final Set<String> monitored;
  final int pauseSeconds;
  final int graceSeconds;
  final bool protectionEnabled;

  /// One of [PauseStyle] ids: breathing, quiet, intent, box, timecheck, hold, quote, alternative.
  final String pauseStyle;

  /// The user's own "do this instead" line, shown by the 'alternative' style.
  final String alternativeText;

  factory PauseConfig.fromMap(Map<dynamic, dynamic> m) => PauseConfig(
    monitored: ((m['monitored'] as List?) ?? const []).cast<String>().toSet(),
    pauseSeconds: (m['pauseSeconds'] as int?) ?? 10,
    graceSeconds: (m['graceSeconds'] as int?) ?? 60,
    protectionEnabled: m['protectionEnabled'] == true,
    pauseStyle: (m['pauseStyle'] as String?) ?? 'breathing',
    alternativeText: (m['alternativeText'] as String?) ?? '',
    screenTimeSelected: (m['screenTimeSelected'] as int?) ?? 0,
    pauseStyles: (() {
      final l = ((m['pauseStyles'] as List?) ?? const []).cast<String>();
      return l.isEmpty ? [(m['pauseStyle'] as String?) ?? 'breathing'] : l;
    })(),
    accentColor:
        ((m['accentColor'] as num?)?.toInt() ?? 0xFFCFCBF2) & 0xFFFFFFFF,
    pauseBackground: (m['pauseBackground'] as String?) ?? 'black',
    themeMode: (m['themeMode'] as String?) ?? 'dark',
    pauseLayout: (m['pauseLayout'] as String?) ?? 'card',
    backgroundImage: (m['backgroundImage'] as String?) ?? '',
    imageDim: ((m['imageDim'] as num?)?.toInt() ?? 55).clamp(0, 90),
    imageBlur: m['imageBlur'] != false,
    imageFit: ((m['imageFit'] as String?) ?? 'fill'),
    imageZoom: ((m['imageZoom'] as num?)?.toInt() ?? 100).clamp(100, 300),
    imageX: ((m['imageX'] as num?)?.toInt() ?? 0).clamp(-100, 100),
    imageY: ((m['imageY'] as num?)?.toInt() ?? 0).clamp(-100, 100),
    showStats: m['showStats'] != false,
    breathPace: (m['breathPace'] as String?) ?? 'balanced',
    haptics: m['haptics'] != false,
    reduceMotion: m['reduceMotion'] == true,
  );
}

/// iOS: a pause that the Shortcuts App Intent asked our app to show.
class PauseRequest {
  const PauseRequest({
    required this.pkg,
    required this.label,
    required this.style,
    required this.seconds,
    this.alternative = '',
    this.opensToday = 1,
    this.minutesToday,
  });

  /// Identifies the app (iOS: the Shortcuts app key, e.g. "instagram").
  final String pkg;
  final String label;
  final String style;
  final int seconds;
  final String alternative;
  final int opensToday;

  /// Minutes this app was in the foreground today; null where the platform cannot say (iOS).
  final int? minutesToday;

  factory PauseRequest.fromMap(Map<dynamic, dynamic> m) => PauseRequest(
    pkg: (m['pkg'] as String?) ?? '',
    label: (m['label'] as String?) ?? 'the app',
    style: (m['style'] as String?) ?? 'breathing',
    seconds: (m['seconds'] as int?) ?? 10,
    alternative: (m['alternative'] as String?) ?? '',
    opensToday: (m['opensToday'] as int?) ?? 1,
    minutesToday: m['minutesToday'] as int?,
  );
}

class TodayStats {
  const TodayStats({
    required this.shown,
    required this.continued,
    required this.wentBack,
  });
  final int shown;
  final int continued;
  final int wentBack;

  factory TodayStats.fromMap(Map<dynamic, dynamic> m) => TodayStats(
    shown: (m['shown'] as int?) ?? 0,
    continued: (m['continued'] as int?) ?? 0,
    wentBack: (m['wentBack'] as int?) ?? 0,
  );
}

/// Contract between Flutter and the platform enforcement layer.
/// Android is implemented in Kotlin; iOS will be implemented with Screen Time extensions.
abstract class PausePlatformService {
  Future<PermissionStatus> getPermissionStatus();
  Future<void> openUsageAccessSettings();
  Future<void> openOverlaySettings();
  Future<void> openBatterySettings();
  Future<void> requestNotifications();
  Future<List<InstalledApp>> getInstalledApps();
  Future<PauseConfig> getConfig();
  Future<PauseConfig> saveConfig({
    Set<String>? monitored,
    int? pauseSeconds,
    int? graceSeconds,
    String? pauseStyle,
    List<String>? pauseStyles,
    String? alternativeText,
    int? accentColor,
    String? pauseBackground,
    String? themeMode,
    String? breathPace,
    bool? haptics,
    bool? reduceMotion,
    String? pauseLayout,
    int? imageDim,
    bool? imageBlur,
    String? imageFit,
    int? imageZoom,
    int? imageX,
    int? imageY,
    bool? showStats,
  });

  /// Keeps a copy of the picked picture and uses it as the pause background.
  Future<PauseConfig> setBackgroundImage(String path);

  /// Deletes the picture; the pause background falls back to black.
  Future<PauseConfig> clearBackgroundImage();
  Future<void> startProtection();
  Future<void> stopProtection();
  Future<bool> isProtectionRunning();
  Future<TodayStats> getTodayStats();
  Future<void> clearData();

  /// iOS: the pause the App Intent queued for us, or null. Android always returns null.
  Future<PauseRequest?> getPendingPause();

  /// iOS: report how the user left the pause. [outcome] is "continued" or "wentBack".
  /// On "continued" the native side grants a short pass and opens the target app.
  Future<void> completePause({
    required String pkg,
    required String outcome,
    String? reason,
  });

  /// iOS: show Apple's Screen Time app picker. Returns how many items are selected,
  /// or null when the platform has no such picker (Android).
  Future<int?> pickApps();
}

class MethodChannelPauseService implements PausePlatformService {
  static const _ch = MethodChannel('openpause/platform');

  @override
  Future<PermissionStatus> getPermissionStatus() async =>
      PermissionStatus.fromMap(
        await _ch.invokeMapMethod<dynamic, dynamic>('getPermissionStatus') ??
            {},
      );

  @override
  Future<void> openUsageAccessSettings() =>
      _ch.invokeMethod('openUsageAccessSettings');

  @override
  Future<void> openOverlaySettings() => _ch.invokeMethod('openOverlaySettings');

  @override
  Future<void> openBatterySettings() => _ch.invokeMethod('openBatterySettings');

  @override
  Future<void> requestNotifications() =>
      _ch.invokeMethod('requestNotifications');

  @override
  Future<List<InstalledApp>> getInstalledApps() async {
    final raw = await _ch.invokeListMethod<dynamic>('getInstalledApps') ?? [];
    return raw.map((e) {
      final m = e as Map<dynamic, dynamic>;
      return InstalledApp(
        package: m['package'] as String,
        label: m['label'] as String,
        icon: base64Decode(m['icon'] as String),
      );
    }).toList();
  }

  @override
  Future<PauseConfig> getConfig() async => PauseConfig.fromMap(
    await _ch.invokeMapMethod<dynamic, dynamic>('getConfig') ?? {},
  );

  @override
  Future<PauseConfig> saveConfig({
    Set<String>? monitored,
    int? pauseSeconds,
    int? graceSeconds,
    String? pauseStyle,
    List<String>? pauseStyles,
    String? alternativeText,
    int? accentColor,
    String? pauseBackground,
    String? themeMode,
    String? breathPace,
    bool? haptics,
    bool? reduceMotion,
    String? pauseLayout,
    int? imageDim,
    bool? imageBlur,
    String? imageFit,
    int? imageZoom,
    int? imageX,
    int? imageY,
    bool? showStats,
  }) async {
    final res = await _ch.invokeMapMethod<dynamic, dynamic>('saveConfig', {
      'monitored': ?monitored?.toList(),
      'pauseSeconds': ?pauseSeconds,
      'graceSeconds': ?graceSeconds,
      'pauseStyle': ?pauseStyle,
      'pauseStyles': ?pauseStyles,
      'alternativeText': ?alternativeText,
      'accentColor': ?accentColor,
      'pauseBackground': ?pauseBackground,
      'themeMode': ?themeMode,
      'breathPace': ?breathPace,
      'haptics': ?haptics,
      'reduceMotion': ?reduceMotion,
      'pauseLayout': ?pauseLayout,
      'imageDim': ?imageDim,
      'imageBlur': ?imageBlur,
      'imageFit': ?imageFit,
      'imageZoom': ?imageZoom,
      'imageX': ?imageX,
      'imageY': ?imageY,
      'showStats': ?showStats,
    });
    return PauseConfig.fromMap(res ?? {});
  }

  @override
  Future<PauseConfig> setBackgroundImage(String path) async =>
      PauseConfig.fromMap(
        await _ch.invokeMapMethod<dynamic, dynamic>('setBackgroundImage', {
              'path': path,
            }) ??
            {},
      );

  @override
  Future<PauseConfig> clearBackgroundImage() async => PauseConfig.fromMap(
    await _ch.invokeMapMethod<dynamic, dynamic>('clearBackgroundImage') ?? {},
  );

  @override
  Future<void> startProtection() => _ch.invokeMethod('startProtection');

  @override
  Future<void> stopProtection() => _ch.invokeMethod('stopProtection');

  @override
  Future<bool> isProtectionRunning() async =>
      (await _ch.invokeMethod<bool>('isProtectionRunning')) ?? false;

  @override
  Future<TodayStats> getTodayStats() async => TodayStats.fromMap(
    await _ch.invokeMapMethod<dynamic, dynamic>('getTodayStats') ?? {},
  );

  @override
  Future<void> clearData() => _ch.invokeMethod('clearData');

  @override
  Future<PauseRequest?> getPendingPause() async {
    try {
      final m = await _ch.invokeMapMethod<dynamic, dynamic>('getPendingPause');
      return m == null ? null : PauseRequest.fromMap(m);
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> completePause({
    required String pkg,
    required String outcome,
    String? reason,
  }) async {
    try {
      await _ch.invokeMethod('completePause', {
        'pkg': pkg,
        'outcome': outcome,
        'reason': ?reason,
      });
    } on MissingPluginException {
      // Not an iOS build: nothing to complete.
    }
  }

  @override
  Future<int?> pickApps() async {
    try {
      return await _ch.invokeMethod<int>('pickApps');
    } on MissingPluginException {
      return null;
    }
  }
}
