import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_pause/app.dart';
import 'package:open_pause/core/platform/pause_platform_service.dart';
import 'package:open_pause/core/state/app_controller.dart';

import 'widget_test.dart' show FakePlatform;

Future<(FakePlatform, AppController)> start(
  WidgetTester t, {
  bool granted = false,
  bool battery = true,
  Set<String> monitored = const {},
  bool batteryPrompted = false,
  bool appsPrompted = false,
}) async {
  final fake = FakePlatform(granted: granted, battery: battery);
  fake.cfg = PauseConfig(
    monitored: monitored,
    pauseSeconds: 10,
    graceSeconds: 60,
    protectionEnabled: false,
  );
  t.view.physicalSize = const Size(900, 4800);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final c = AppController(fake)
    ..batteryPrompted = batteryPrompted
    ..appsPrompted = appsPrompted;
  await t.pumpWidget(OpenPauseApp(controller: c));
  await t.pumpAndSettle();
  return (fake, c);
}

void main() {
  testWidgets(
    'without the two required permissions only the setup guide shows',
    (t) async {
      await start(t);
      expect(find.byKey(const Key('setup_title')), findsOneWidget);
      expect(find.text('Usage access'), findsOneWidget);
      expect(find.text('Display over other apps'), findsOneWidget);
      // The cards stay short: the guide text lives in a popup behind the (i) button.
      expect(find.textContaining('cannot read your messages'), findsNothing);
      await t.tap(find.byKey(const Key('guide_usage')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('guide_popup')), findsOneWidget);
      expect(find.textContaining('which app is in front'), findsOneWidget);
      expect(find.textContaining('cannot read your messages'), findsOneWidget);
      expect(
        find.textContaining('Switch on "Permit usage access"'),
        findsOneWidget,
      );
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('guide_popup')), findsNothing);
      // The rest of the app is not reachable.
      expect(find.text('Protection is off'), findsNothing);
      expect(find.byKey(const Key('tab_home')), findsNothing);
      final cont = t.widget<FilledButton>(
        find.byKey(const Key('setup_continue')),
      );
      expect(cont.onPressed, isNull);
      expect(find.text('0 of 2 required permissions allowed'), findsOneWidget);
    },
  );

  testWidgets(
    'Allow buttons open the right settings; help card opens App info',
    (t) async {
      final (fake, _) = await start(t);
      await t.tap(find.text('Allow usage access'));
      await t.pumpAndSettle();
      expect(fake.usageOpened, 1);
      // The "denied access" help is a one-line tile; the exact steps are in its popup.
      expect(find.textContaining('Allow restricted settings'), findsNothing);
      await t.tap(find.byKey(const Key('restricted_help_tile')));
      await t.pumpAndSettle();
      expect(find.textContaining('Allow restricted settings'), findsOneWidget);
      await t.tap(find.byKey(const Key('open_app_info')));
      await t.pumpAndSettle();
      expect(fake.appInfoOpened, 1);
    },
  );

  testWidgets('the guide popup can open the settings screen directly', (
    t,
  ) async {
    final (fake, _) = await start(t);
    await t.tap(find.byKey(const Key('guide_usage')));
    await t.pumpAndSettle();
    await t.tap(find.text('Open settings'));
    await t.pumpAndSettle();
    expect(fake.usageOpened, 1);
    expect(find.byKey(const Key('guide_popup')), findsNothing);
  });

  testWidgets('granting both permissions enables Continue and opens the app', (
    t,
  ) async {
    final (fake, c) = await start(t, appsPrompted: true);
    fake.granted = true;
    await c.refresh();
    await t.pumpAndSettle();
    expect(find.text('2 of 2 required permissions allowed'), findsOneWidget);
    final cont = t.widget<FilledButton>(
      find.byKey(const Key('setup_continue')),
    );
    expect(cont.onPressed, isNotNull);
    await t.tap(find.byKey(const Key('setup_continue')));
    await t.pumpAndSettle();
    // Battery is fine in this fake, so no popup: straight to Home.
    expect(find.byKey(const Key('battery_dialog')), findsNothing);
    expect(find.text('Protection is off'), findsOneWidget);
  });

  testWidgets(
    'Continue without unrestricted battery shows the reminder first',
    (t) async {
      final (fake, c) = await start(t, battery: false, appsPrompted: true);
      fake.granted = true;
      await c.refresh();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('setup_continue')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('battery_dialog')), findsOneWidget);
      expect(find.textContaining('no pause screen appears'), findsOneWidget);
      expect(find.textContaining('switch itself off'), findsOneWidget);
      await t.tap(find.byKey(const Key('battery_allow')));
      await t.pumpAndSettle();
      expect(fake.batteryOpened, 1);
      expect(find.text('Protection is off'), findsOneWidget);
    },
  );

  testWidgets(
    'on opening the app, a battery reminder shows until it is allowed',
    (t) async {
      final (fake, _) = await start(
        t,
        granted: true,
        battery: false,
        monitored: {'com.example.video'},
      );
      expect(find.byKey(const Key('battery_dialog')), findsOneWidget);
      await t.tap(find.byKey(const Key('battery_not_now')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('battery_dialog')), findsNothing);
      expect(fake.batteryOpened, 0);
    },
  );

  testWidgets('no reminder when battery is already unrestricted', (t) async {
    await start(t, granted: true, monitored: {'com.example.video'});
    expect(find.byKey(const Key('battery_dialog')), findsNothing);
  });

  testWidgets('with no apps chosen, the app opens the app picker by itself', (
    t,
  ) async {
    await start(t, granted: true);
    expect(find.byKey(const Key('apps_intro')), findsOneWidget);
    expect(find.text('Apps to pause'), findsWidgets);
    expect(find.byKey(const Key('app_com.example.video')), findsOneWidget);
  });

  testWidgets('switching on with no apps sends you to pick apps, then starts', (
    t,
  ) async {
    final (fake, _) = await start(t, granted: true, appsPrompted: true);
    await t.tap(find.byKey(const Key('protectionSwitch')));
    await t.pumpAndSettle();
    expect(
      find.text('Choose at least one app to pause first.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('apps_intro')), findsOneWidget);
    expect(fake.running, isFalse);
    await t.tap(find.byKey(const Key('app_com.example.video')));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(fake.running, isTrue);
    expect(find.text('Protection is on'), findsOneWidget);
  });

  testWidgets('a permission removed later brings the setup guide back', (
    t,
  ) async {
    final (fake, c) = await start(
      t,
      granted: true,
      monitored: {'com.example.video'},
      batteryPrompted: true,
    );
    expect(find.text('Protection is off'), findsOneWidget);
    fake.granted = false;
    await c.refresh();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('setup_title')), findsOneWidget);
  });
}
