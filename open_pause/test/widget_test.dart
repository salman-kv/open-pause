import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_pause/app.dart';
import 'package:open_pause/core/platform/pause_platform_service.dart';
import 'package:open_pause/core/state/app_controller.dart';

class FakePlatform implements PausePlatformService {
  FakePlatform({this.granted = false});
  bool granted;
  bool running = false;
  PauseConfig cfg = const PauseConfig(
    monitored: {},
    pauseSeconds: 10,
    graceSeconds: 60,
    protectionEnabled: false,
  );

  @override
  Future<PermissionStatus> getPermissionStatus() async => PermissionStatus(
    usageAccess: granted,
    overlay: granted,
    notifications: true,
    batteryUnrestricted: true,
  );
  @override
  Future<PauseConfig> getConfig() async => cfg;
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
  }) async {
    final styles =
        pauseStyles ?? (pauseStyle != null ? [pauseStyle] : cfg.pauseStyles);
    cfg = PauseConfig(
      monitored: monitored ?? cfg.monitored,
      pauseSeconds: pauseSeconds ?? cfg.pauseSeconds,
      graceSeconds: graceSeconds ?? cfg.graceSeconds,
      pauseStyle: styles.first,
      pauseStyles: styles,
      alternativeText: alternativeText ?? cfg.alternativeText,
      accentColor: accentColor ?? cfg.accentColor,
      pauseBackground: pauseBackground ?? cfg.pauseBackground,
      themeMode: themeMode ?? cfg.themeMode,
      protectionEnabled: running,
    );
    return cfg;
  }

  @override
  Future<List<InstalledApp>> getInstalledApps() async => [
    InstalledApp(
      package: 'com.example.video',
      label: 'Video',
      icon: Uint8List(0),
    ),
  ];
  @override
  Future<bool> isProtectionRunning() async => running;
  @override
  Future<void> startProtection() async => running = true;
  @override
  Future<void> stopProtection() async => running = false;
  @override
  Future<TodayStats> getTodayStats() async =>
      const TodayStats(shown: 3, continued: 1, wentBack: 2);
  @override
  Future<void> clearData() async {}
  PauseRequest? pending;
  String? completedOutcome;
  String? completedReason;
  @override
  Future<PauseRequest?> getPendingPause() async {
    final p = pending;
    pending = null;
    return p;
  }

  @override
  Future<void> completePause({
    required String pkg,
    required String outcome,
    String? reason,
  }) async {
    completedOutcome = outcome;
    completedReason = reason;
  }

  @override
  Future<int?> pickApps() async => null;
  @override
  Future<void> openUsageAccessSettings() async {}
  @override
  Future<void> openOverlaySettings() async {}
  @override
  Future<void> openBatterySettings() async {}
  @override
  Future<void> requestNotifications() async {}
}

Future<FakePlatform> pumpApp(
  WidgetTester t, {
  bool granted = true,
  PauseConfig? cfg,
}) async {
  final fake = FakePlatform(granted: granted);
  if (cfg != null) fake.cfg = cfg;
  t.view.physicalSize = const Size(900, 2600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(OpenPauseApp(controller: AppController(fake)));
  await t.pumpAndSettle();
  return fake;
}

Future<void> openTab(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'switch is disabled until permissions granted and an app is chosen',
    (t) async {
      await pumpApp(t, granted: false);

      expect(find.text('Protection is off'), findsOneWidget);
      expect(find.text('Allow permissions'), findsOneWidget);
      final sw = t.widget<Switch>(find.byKey(const Key('protectionSwitch')));
      expect(sw.onChanged, isNull);
      expect(
        find.text('3'),
        findsOneWidget,
      ); // today's pauses from the platform
    },
  );

  testWidgets(
    'with permissions and one app selected, protection can be switched on',
    (t) async {
      final fake = await pumpApp(
        t,
        cfg: const PauseConfig(
          monitored: {'com.example.video'},
          pauseSeconds: 10,
          graceSeconds: 60,
          protectionEnabled: false,
        ),
      );
      await t.tap(find.byKey(const Key('protectionSwitch')));
      await t.pumpAndSettle();
      expect(fake.running, isTrue);
      expect(find.text('Protection is on'), findsOneWidget);
    },
  );

  testWidgets('changing pause length persists through the platform', (t) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    await t.ensureVisible(find.byKey(const Key('pause_15')));
    await t.tap(find.byKey(const Key('pause_15')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseSeconds, 15);
  });

  testWidgets('tapping a style adds it; several styles make a random mix', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    expect(find.text('One fixed style'), findsOneWidget);

    await t.tap(find.byKey(const Key('style_intent')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles, ['breathing', 'intent']);
    expect(find.text('Random mix of 2 styles'), findsOneWidget);

    await t.tap(find.byKey(const Key('style_hold')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles, ['breathing', 'intent', 'hold']);
    expect(find.text('Random mix of 3 styles'), findsOneWidget);
  });

  testWidgets('a style can be removed, but never the last one', (t) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    await t.tap(find.byKey(const Key('style_box')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('style_breathing')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles, ['box']);

    await t.tap(find.byKey(const Key('style_box'))); // the only one left
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles, ['box']);
  });

  testWidgets('Shuffle all selects every style and Just one goes back to one', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    await t.tap(find.byKey(const Key('styleModeToggle')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles.length, 8);
    expect(find.text('Just one'), findsOneWidget);

    await t.tap(find.byKey(const Key('styleModeToggle')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles.length, 1);
  });

  testWidgets('"alternative" field appears when selected and saves the text', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    expect(find.byKey(const Key('alternativeField')), findsNothing);
    await t.ensureVisible(find.byKey(const Key('style_alternative')));
    await t.tap(find.byKey(const Key('style_alternative')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('alternativeField')));
    await t.enterText(find.byKey(const Key('alternativeField')), 'Call mum');
    await t.pump(const Duration(seconds: 1));
    expect(fake.cfg.alternativeText, 'Call mum');
  });

  testWidgets('preview opens the pause screen with the chosen style', (
    t,
  ) async {
    await pumpApp(t);
    await openTab(t, 'tab_styles');
    await t.tap(find.byKey(const Key('preview_quote')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('quoteText')), findsOneWidget);
    await t.tap(find.byKey(const Key('pauseGoBack')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('quoteText')), findsNothing);
  });

  testWidgets('appearance: theme mode, accent and pause background are saved', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_appearance');

    await t.tap(find.text('Dark'));
    await t.pumpAndSettle();
    expect(fake.cfg.themeMode, 'dark');
    expect(
      t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );

    await t.tap(find.byKey(const Key('accent_ffe07a5f')));
    await t.pumpAndSettle();
    expect(fake.cfg.accentColor, 0xFFE07A5F);

    await t.tap(find.text('Black'));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseBackground, 'black');
    final preview = t.widget<AnimatedContainer>(
      find.byKey(const Key('pausePreview')),
    );
    expect((preview.decoration as BoxDecoration).color, Colors.black);
  });

  testWidgets('custom hue slider sets a custom accent colour', (t) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_appearance');
    await t.drag(find.byKey(const Key('hueSlider')), const Offset(150, 0));
    await t.pumpAndSettle();
    expect(fake.cfg.accentColor, isNot(0xFF3E7CB1));
    expect(fake.cfg.accentColor >> 24, 0xFF);
  });
}
