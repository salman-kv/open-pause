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
      monitored: {}, pauseSeconds: 10, graceSeconds: 60, protectionEnabled: false);

  @override
  Future<PermissionStatus> getPermissionStatus() async => PermissionStatus(
      usageAccess: granted, overlay: granted, notifications: true, batteryUnrestricted: true);
  @override
  Future<PauseConfig> getConfig() async => cfg;
  @override
  Future<PauseConfig> saveConfig({
    Set<String>? monitored,
    int? pauseSeconds,
    int? graceSeconds,
    String? pauseStyle,
    String? alternativeText,
  }) async {
    cfg = PauseConfig(
      monitored: monitored ?? cfg.monitored,
      pauseSeconds: pauseSeconds ?? cfg.pauseSeconds,
      graceSeconds: graceSeconds ?? cfg.graceSeconds,
      pauseStyle: pauseStyle ?? cfg.pauseStyle,
      alternativeText: alternativeText ?? cfg.alternativeText,
      protectionEnabled: running,
    );
    return cfg;
  }

  @override
  Future<List<InstalledApp>> getInstalledApps() async => [
        InstalledApp(package: 'com.example.video', label: 'Video', icon: Uint8List(0)),
      ];
  @override
  Future<bool> isProtectionRunning() async => running;
  @override
  Future<void> startProtection() async => running = true;
  @override
  Future<void> stopProtection() async => running = false;
  @override
  Future<TodayStats> getTodayStats() async => const TodayStats(shown: 3, continued: 1, wentBack: 2);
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
  Future<void> completePause(
      {required String pkg, required String outcome, String? reason}) async {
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

void main() {
  testWidgets('switch is disabled until permissions granted and an app is chosen', (t) async {
    final fake = FakePlatform(granted: false);
    await t.pumpWidget(OpenPauseApp(controller: AppController(fake)));
    await t.pumpAndSettle();

    expect(find.text('Protection is off'), findsOneWidget);
    expect(find.text('Allow permissions'), findsOneWidget);
    final sw = t.widget<SwitchListTile>(find.byKey(const Key('protectionSwitch')));
    expect(sw.onChanged, isNull);
    // Stats from the platform are shown (scroll: the list builds off-screen items lazily).
    await t.scrollUntilVisible(find.text('3'), 300);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('with permissions and one app selected, protection can be switched on', (t) async {
    final fake = FakePlatform(granted: true)
      ..cfg = const PauseConfig(
          monitored: {'com.example.video'}, pauseSeconds: 10, graceSeconds: 60, protectionEnabled: false);
    await t.pumpWidget(OpenPauseApp(controller: AppController(fake)));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('protectionSwitch')));
    await t.pumpAndSettle();
    expect(fake.running, isTrue);
    expect(find.text('Protection is on'), findsOneWidget);
  });

  testWidgets('changing pause length persists through the platform', (t) async {
    final fake = FakePlatform(granted: true);
    // A tall screen: the settings card is now long enough to push these chips off a default one.
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(OpenPauseApp(controller: AppController(fake)));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('pause_15')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseSeconds, 15);
  });

  testWidgets('choosing a pause style persists through the platform', (t) async {
    final fake = FakePlatform(granted: true);
    await t.pumpWidget(OpenPauseApp(controller: AppController(fake)));
    await t.pumpAndSettle();

    await t.ensureVisible(find.byKey(const Key('style_intent')));
    await t.tap(find.byKey(const Key('style_intent')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyle, 'intent');
  });

  testWidgets('every pause style can be chosen and "alternative" saves the user text', (t) async {
    final fake = FakePlatform(granted: true);
    await t.pumpWidget(OpenPauseApp(controller: AppController(fake)));
    await t.pumpAndSettle();

    for (final id in ['box', 'timecheck', 'hold', 'quote']) {
      await t.ensureVisible(find.byKey(Key('style_$id')));
      await t.tap(find.byKey(Key('style_$id')));
      await t.pumpAndSettle();
      expect(fake.cfg.pauseStyle, id);
    }

    await t.ensureVisible(find.byKey(const Key('style_alternative')));
    await t.tap(find.byKey(const Key('style_alternative')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('alternativeField')), 'Call mum');
    await t.pump(const Duration(seconds: 1));
    expect(fake.cfg.alternativeText, 'Call mum');
  });
}
