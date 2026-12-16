import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_pause/app.dart';
import 'package:open_pause/core/platform/pause_platform_service.dart';
import 'package:open_pause/core/state/app_controller.dart';
import 'package:open_pause/features/pause/pause_screen.dart';

import 'widget_test.dart' show FakePlatform;

PauseRequest req(
  String style, {
  int seconds = 3,
  int opens = 4,
  String alt = '',
}) => PauseRequest(
  pkg: 'instagram',
  label: 'Instagram',
  style: style,
  seconds: seconds,
  alternative: alt,
  opensToday: opens,
);

Future<void> show(
  WidgetTester t,
  PauseRequest r, {
  VoidCallback? onBack,
  void Function(String?)? onContinue,
}) async {
  await t.pumpWidget(
    MaterialApp(
      home: PauseScreen(
        request: r,
        onGoBack: onBack ?? () {},
        onContinue: onContinue ?? (_) {},
      ),
    ),
  );
}

FilledButton continueButton(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(const Key('pauseContinue')));

void main() {
  testWidgets('countdown styles unlock Continue only after the pause length', (
    t,
  ) async {
    String? got = 'unset';
    await show(t, req('breathing', seconds: 3), onContinue: (r) => got = r);

    expect(continueButton(t).onPressed, isNull);
    expect(find.text('Continue in 3'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Continue in 1'), findsOneWidget);
    expect(continueButton(t).onPressed, isNull);

    await t.pump(const Duration(seconds: 1));
    expect(find.text('Continue to Instagram'), findsOneWidget);
    await t.tap(find.byKey(const Key('pauseContinue')));
    expect(got, isNull);
  });

  testWidgets('Go back calls back at any time', (t) async {
    var back = 0;
    await show(t, req('quiet'), onBack: () => back++);
    await t.tap(find.byKey(const Key('pauseGoBack')));
    expect(back, 1);
  });

  testWidgets(
    'intent style stays locked until a reason is chosen and returns it',
    (t) async {
      String? got;
      await show(t, req('intent', seconds: 2), onContinue: (r) => got = r);
      await t.pump(const Duration(seconds: 3));

      expect(find.text('Choose one to continue'), findsOneWidget);
      expect(continueButton(t).onPressed, isNull);

      await t.tap(find.byKey(const Key('reason_Look something up')));
      await t.pump();
      expect(continueButton(t).onPressed, isNotNull);
      await t.tap(find.byKey(const Key('pauseContinue')));
      expect(got, 'Look something up');
    },
  );

  testWidgets(
    'hold style: no wait, a short press does not unlock, a 3 s press does',
    (t) async {
      await show(t, req('hold', seconds: 30));
      expect(find.text('Hold the circle to continue'), findsOneWidget);

      final g = await t.startGesture(
        t.getCenter(find.byKey(const Key('holdRing'))),
      );
      await t.pump(const Duration(seconds: 1));
      await g.up();
      await t.pump();
      expect(continueButton(t).onPressed, isNull);

      final g2 = await t.startGesture(
        t.getCenter(find.byKey(const Key('holdRing'))),
      );
      await t.pump(); // the first frame only starts the animation clock
      await t.pump(const Duration(milliseconds: 3100));
      await g2.up();
      await t.pump();
      expect(find.text('Done'), findsOneWidget);
      expect(continueButton(t).onPressed, isNotNull);
    },
  );

  testWidgets(
    'time check shows the opens count; alternative shows the user text',
    (t) async {
      await show(t, req('timecheck', opens: 7));
      expect(find.text('7'), findsOneWidget);
      expect(find.text('times you opened Instagram today'), findsOneWidget);

      await show(t, req('alternative', alt: 'Call mum'));
      await t.pump();
      expect(find.text('Call mum'), findsOneWidget);
    },
  );

  testWidgets('box breathing starts on "Breathe in" and moves to "Hold"', (
    t,
  ) async {
    await show(t, req('box', seconds: 20));
    expect(find.text('Breathe in'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Hold'), findsOneWidget);
  });

  testWidgets('quote style shows a quotation', (t) async {
    await show(t, req('quote'));
    expect(find.byKey(const Key('quoteText')), findsOneWidget);
  });

  testWidgets(
    'a queued pause (iOS) covers the app, and Continue reports back',
    (t) async {
      final fake = FakePlatform(granted: true)
        ..pending = req('quiet', seconds: 1);
      final controller = AppController(fake, pollPendingPause: true);
      await t.pumpWidget(OpenPauseApp(controller: controller));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 2));

      expect(find.byKey(const Key('pauseContinue')), findsOneWidget);
      expect(continueButton(t).onPressed, isNotNull);
      await t.tap(find.byKey(const Key('pauseContinue')));
      await t.pumpAndSettle();

      expect(fake.completedOutcome, 'continued');
      expect(find.byKey(const Key('pauseContinue')), findsNothing);
      expect(controller.pendingPause, isNull);
    },
  );

  testWidgets('without iOS polling, Android never shows a queued pause', (
    t,
  ) async {
    final fake = FakePlatform(granted: true)..pending = req('quiet');
    await t.pumpWidget(
      OpenPauseApp(controller: AppController(fake, pollPendingPause: false)),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pauseContinue')), findsNothing);
  });

  test('a negative (signed) ARGB colour from native is read as the same colour', () {
    final c = PauseConfig.fromMap({'accentColor': 0xFF3E7CB1 - 0x100000000});
    expect(c.accentColor, 0xFF3E7CB1);
  });

  testWidgets('iOS apps screen shows both routes', (t) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final fake = FakePlatform(granted: false);
      final c = AppController(fake, pollPendingPause: false);
      await t.pumpWidget(OpenPauseApp(controller: c));
      await t.pumpAndSettle();

      // iOS needs no up-front permission, so the app list is reachable.
      await t.tap(find.text('Apps to pause'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('pickScreenTimeApps')), findsOneWidget);

      await t.tap(find.byKey(const Key('ios_app_instagram')));
      await t.pumpAndSettle();
      expect(fake.cfg.monitored, contains('instagram'));
    } finally {
      // Must be reset inside the test: Flutter checks for leftover overrides before tearDown.
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
