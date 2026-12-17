import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_pause/app.dart';
import 'package:open_pause/core/platform/pause_platform_service.dart';
import 'package:open_pause/core/state/app_controller.dart';
import 'package:open_pause/core/theme/palette.dart';
import 'package:open_pause/features/pause/pause_screen.dart';
import 'package:open_pause/features/pause/pause_visuals.dart';

import 'widget_test.dart' show FakePlatform;

PauseRequest req(
  String style, {
  int seconds = 3,
  int opens = 4,
  String alt = '',
  int? minutes,
}) => PauseRequest(
  pkg: 'instagram',
  label: 'Instagram',
  style: style,
  seconds: seconds,
  alternative: alt,
  opensToday: opens,
  minutesToday: minutes,
);

Future<void> show(
  WidgetTester t,
  PauseRequest r, {
  VoidCallback? onBack,
  void Function(String?)? onContinue,
  PauseOptions options = const PauseOptions(),
  PausePalette palette = PausePalette.mindful,
  math.Random? random,
}) async {
  // Tall enough for the whole card, so nothing needs scrolling.
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: PauseScreen(
        request: r,
        palette: palette,
        options: options,
        random: random,
        onGoBack: onBack ?? () {},
        onContinue: onContinue ?? (_) {},
      ),
    ),
  );
}

FilledButton continueButton(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(const Key('pauseContinue')));

int answerOf(String q) {
  final p = q.split(' ');
  final a = int.parse(p[0]), b = int.parse(p[2]);
  return p[1] == '+' ? a + b : a - b;
}

List<int> choiceValues(WidgetTester t) => [
  for (final w in t.widgetList<FilledButton>(find.byType(FilledButton)))
    if (w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('choice_'))
      int.parse((w.key! as ValueKey<String>).value.substring(7)),
];

String question(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('challengeQuestion'))).data!;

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
      await t.pump(const Duration(milliseconds: 400));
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
      expect(find.byKey(const Key('pauseProgress')), findsNothing);

      final g = await t.startGesture(
        t.getCenter(find.byKey(const Key('holdRing'))),
      );
      await t.pump(const Duration(seconds: 1));
      await g.up();
      await t.pump(const Duration(milliseconds: 400));
      expect(continueButton(t).onPressed, isNull);

      final g2 = await t.startGesture(
        t.getCenter(find.byKey(const Key('holdRing'))),
      );
      await t.pump(); // the first frame only starts the animation clock
      await t.pump(const Duration(milliseconds: 3100));
      await g2.up();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Press and hold'), findsNothing);
      expect(find.bySemanticsLabel('Done'), findsOneWidget);
      expect(continueButton(t).onPressed, isNotNull);
    },
  );

  testWidgets('time check counts up to the opens and shows the usage', (
    t,
  ) async {
    await show(t, req('timecheck', opens: 7, minutes: 18));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('times you opened Instagram today'), findsOneWidget);
    expect(find.text('18 min in the app so far'), findsOneWidget);
    expect(find.text('18 mins'), findsOneWidget);
    // The opens count lives only inside this style, not in the shared stats area.
    expect(find.text('7 times'), findsNothing);
  });

  testWidgets('alternative shows the user text', (t) async {
    await show(t, req('alternative', alt: 'Call mum'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Call mum'), findsOneWidget);
  });

  testWidgets('box breathing starts on "Breathe in" and moves to "Hold"', (
    t,
  ) async {
    await show(t, req('box', seconds: 20));
    expect(find.text('Breathe in'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Hold'), findsOneWidget);
  });

  testWidgets('breathing follows the pace: calm breathes out for 6 s', (
    t,
  ) async {
    await show(
      t,
      req('breathing', seconds: 30),
      options: const PauseOptions(breathPace: 'calm'),
    );
    expect(find.text('Breathe in'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(milliseconds: 400)); // cross-fade finishes
    expect(find.text('Breathe out'), findsOneWidget);
    await t.pump(const Duration(seconds: 5)); // 10 s: a calm cycle is 10 s long
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Breathe in'), findsOneWidget);
  });

  testWidgets('quote style shows a proper quotation without garbled marks', (
    t,
  ) async {
    await show(t, req('quote'));
    final text = t.widget<Text>(find.byKey(const Key('quoteText'))).data!;
    expect(text.startsWith('“'), isTrue);
    expect(text.endsWith('”'), isTrue);
    expect(text.contains('â'), isFalse);
  });

  testWidgets('look away always waits 20 seconds', (t) async {
    await show(t, req('lookaway', seconds: 3));
    expect(find.text('Look at something far away'), findsOneWidget);
    expect(find.text('Continue in 20'), findsOneWidget);
    await t.pump(const Duration(seconds: 19));
    expect(continueButton(t).onPressed, isNull);
    await t.pump(const Duration(seconds: 1));
    expect(continueButton(t).onPressed, isNotNull);
  });

  testWidgets('challenge: a wrong answer shakes and gives a new sum; a right '
      'answer unlocks Continue', (t) async {
    String? got = 'unset';
    await show(
      t,
      req('challenge', seconds: 30),
      random: math.Random(7),
      onContinue: (r) => got = r,
    );
    expect(find.text('Solve it to continue'), findsOneWidget);
    expect(continueButton(t).onPressed, isNull);
    expect(find.byKey(const Key('pauseProgress')), findsNothing);

    var answer = answerOf(question(t));
    expect(choiceValues(t).length, 4);
    expect(choiceValues(t), contains(answer));
    final wrong = choiceValues(t).firstWhere((v) => v != answer);
    await t.tap(find.byKey(Key('choice_$wrong')));
    await t.pump(const Duration(milliseconds: 100));
    expect(continueButton(t).onPressed, isNull);

    await t.pump(const Duration(milliseconds: 700)); // shake, then a fresh sum
    answer = answerOf(question(t));
    expect(choiceValues(t), contains(answer));
    await t.tap(find.byKey(Key('choice_$answer')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Continue to Instagram'), findsOneWidget);
    expect(continueButton(t).onPressed, isNotNull);
    await t.tap(find.byKey(const Key('pauseContinue')));
    expect(got, isNull);
  });

  testWidgets('card layout scrolls inside a card; full layout does not', (
    t,
  ) async {
    await show(t, req('quiet'));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    await show(t, req('quiet'), options: const PauseOptions(layout: 'full'));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(find.byKey(const Key('pauseTitle')), findsOneWidget);
  });

  testWidgets(
    'usage is a capsule at the top, outside the card; opens-today is not shown',
    (t) async {
      await show(t, req('quiet', opens: 4, minutes: 25));
      expect(find.text('Today\'s usage'), findsOneWidget);
      expect(find.text('25 mins'), findsOneWidget);
      expect(find.text('Opens today'), findsNothing);
      expect(find.text('4 times'), findsNothing);
      // The usage capsule is outside the card, above the app name.
      final nameY = t.getCenter(find.text('Instagram')).dy;
      final usageY = t.getCenter(find.byKey(const Key('statUsage'))).dy;
      expect(usageY < nameY, isTrue);
      expect(usageY < 120, isTrue);

      await show(
        t,
        req('quiet', opens: 1),
      ); // iOS: no minutes, so no stats at all
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Today\'s usage'), findsNothing);
      expect(find.text('1 time'), findsNothing);

      await show(
        t,
        req('quiet', minutes: 25),
        options: const PauseOptions(showStats: false),
      );
      await t.pump(const Duration(milliseconds: 50));
      expect(find.text('Today\'s usage'), findsNothing);
    },
  );

  testWidgets('no extra bar on top: the Continue button itself shows the '
      'countdown', (t) async {
    await show(t, req('quiet', seconds: 4));
    // Nothing like the old thin progress bar is on the screen...
    expect(find.byKey(const Key('pauseProgress')), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    // ...the countdown is on the Continue button, which counts down and then unlocks.
    expect(find.text('Continue in 4'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Continue in 1'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 1));
    expect(continueButton(t).onPressed, isNotNull);
  });

  testWidgets('a photo background shows a scrim with the chosen darkness', (
    t,
  ) async {
    await show(
      t,
      req('quiet'),
      palette: PausePalette.from(
        accent: 0xFFCFCBF2,
        background: 'image',
        image: '/does/not/exist.jpg',
        dim: 70,
        blur: false,
      ),
    );
    final scrim = t.widget<ColoredBox>(find.byKey(const Key('imageScrim')));
    expect(scrim.color.a, closeTo(0.7, 0.01));
  });

  testWidgets(
    'photo size modes: only custom zoom adds a zoom, others pick a BoxFit',
    (t) async {
      PausePalette pal(String fit, {int zoom = 100, int x = 0, int y = 0}) =>
          PausePalette.from(
            accent: 0xFFCFCBF2,
            background: 'image',
            image: '/does/not/exist.jpg',
            blur: false,
            fit: fit,
            zoom: zoom,
            panX: x,
            panY: y,
          );
      BoxFit? fitOf(WidgetTester t) => t.widget<Image>(find.byType(Image)).fit;

      for (final (mode, boxFit) in [
        ('fill', BoxFit.cover),
        ('fit', BoxFit.contain),
        ('stretch', BoxFit.fill),
      ]) {
        await show(t, req('quiet'), palette: pal(mode, zoom: 250));
        expect(fitOf(t), boxFit, reason: mode);
        // Zoom is ignored unless the mode is custom.
        expect(
          find.byKey(const Key('imageZoomed')),
          findsNothing,
          reason: mode,
        );
      }

      await show(
        t,
        req('quiet'),
        palette: pal('custom', zoom: 250, x: -60, y: 40),
      );
      expect(fitOf(t), BoxFit.cover);
      final zoomed = t.widget<Transform>(find.byKey(const Key('imageZoomed')));
      expect(zoomed.transform.getMaxScaleOnAxis(), closeTo(2.5, 0.01));
      expect(zoomed.alignment, const Alignment(-0.6, 0.4));

      // Custom at 1x has nothing to zoom.
      await show(t, req('quiet'), palette: pal('custom'));
      expect(find.byKey(const Key('imageZoomed')), findsNothing);
    },
  );

  testWidgets('reduce motion: visuals stay still, nothing keeps animating', (
    t,
  ) async {
    await show(
      t,
      req('breathing', seconds: 30),
      options: const PauseOptions(reduceMotion: true),
    );
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    expect(find.text('Breathe in'), findsOneWidget);
    // The hint still moves on with the countdown, in calm steps (4 s in, 4 s out).
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('Breathe out'), findsOneWidget);
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'breathing: the pale shape rises while breathing in and comes back out',
    (t) async {
      await show(t, req('breathing', seconds: 30));
      double breath() =>
          (t
                      .widget<CustomPaint>(
                        find.descendant(
                          of: find.byType(BlobsVisual),
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as BlobsPainter)
              .breath;
      await t.pump(const Duration(milliseconds: 200));
      final early = breath();
      await t.pump(const Duration(seconds: 3));
      final late = breath();
      expect(late, greaterThan(early)); // rising during the 4 s breath in
      await t.pump(const Duration(seconds: 5)); // now breathing out
      expect(breath(), lessThan(late));
    },
  );

  testWidgets('with motion on, the breathing orb keeps animating', (t) async {
    await show(t, req('breathing', seconds: 30));
    await t.pump(const Duration(milliseconds: 600));
    expect(t.binding.hasScheduledFrame, isTrue);
  });

  testWidgets(
    'a queued pause (iOS) covers the app, and Continue reports back',
    (t) async {
      final fake = FakePlatform(granted: true)
        ..cfg = const PauseConfig(
          monitored: {},
          pauseSeconds: 10,
          graceSeconds: 60,
          protectionEnabled: false,
          reduceMotion: true,
        )
        ..pending = req('quiet', seconds: 1);
      t.view.physicalSize = const Size(900, 2000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final controller = AppController(fake, pollPendingPause: true)
        ..appsPrompted = true
        ..batteryPrompted = true;
      await t.pumpWidget(OpenPauseApp(controller: controller));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 1));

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
      OpenPauseApp(
        controller: AppController(fake, pollPendingPause: false)
          ..appsPrompted = true
          ..batteryPrompted = true,
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pauseContinue')), findsNothing);
  });

  test(
    'a negative (signed) ARGB colour from native is read as the same colour',
    () {
      final c = PauseConfig.fromMap({'accentColor': 0xFF3E7CB1 - 0x100000000});
      expect(c.accentColor, 0xFF3E7CB1);
    },
  );

  testWidgets('iOS apps screen shows both routes', (t) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final fake = FakePlatform(granted: false);
      final c = AppController(fake, pollPendingPause: false)
        ..appsPrompted = true
        ..batteryPrompted = true;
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
