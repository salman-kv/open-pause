import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_pause/app.dart';
import 'package:open_pause/core/platform/pause_platform_service.dart';
import 'package:open_pause/core/state/app_controller.dart';
import 'package:open_pause/core/theme/palette.dart';
import 'package:open_pause/features/pause/pause_screen.dart';
import 'package:open_pause/features/styles/style_catalog.dart';

class FakePlatform implements PausePlatformService {
  FakePlatform({this.granted = false, this.battery = true});
  bool granted;

  /// Whether the fake phone reports "unrestricted battery".
  bool battery;
  int usageOpened = 0;
  int batteryOpened = 0;
  bool running = false;
  PauseConfig cfg = const PauseConfig(
    monitored: {},
    pauseSeconds: 10,
    graceSeconds: 60,
    protectionEnabled: false,
  );

  PauseConfig _with({
    Set<String>? monitored,
    int? pauseSeconds,
    int? graceSeconds,
    List<String>? styles,
    String? alternativeText,
    List<String>? customQuotes,
    String? quoteMode,
    List<FavContact>? favContacts,
    List<Hobby>? hobbies,
    int? accentColor,
    String? pauseBackground,
    String? themeMode,
    String? breathPace,
    bool? haptics,
    bool? reduceMotion,
    String? pauseLayout,
    String? backgroundImage,
    int? imageDim,
    bool? imageBlur,
    String? imageFit,
    int? imageZoom,
    int? imageX,
    int? imageY,
    bool? showStats,
  }) {
    final s = styles ?? cfg.pauseStyles;
    return PauseConfig(
      monitored: monitored ?? cfg.monitored,
      pauseSeconds: pauseSeconds ?? cfg.pauseSeconds,
      graceSeconds: graceSeconds ?? cfg.graceSeconds,
      pauseStyle: s.first,
      pauseStyles: s,
      alternativeText: alternativeText ?? cfg.alternativeText,
      customQuotes: customQuotes ?? cfg.customQuotes,
      quoteMode: quoteMode ?? cfg.quoteMode,
      favContacts: favContacts ?? cfg.favContacts,
      hobbies: hobbies ?? cfg.hobbies,
      accentColor: accentColor ?? cfg.accentColor,
      pauseBackground: pauseBackground ?? cfg.pauseBackground,
      themeMode: themeMode ?? cfg.themeMode,
      breathPace: breathPace ?? cfg.breathPace,
      haptics: haptics ?? cfg.haptics,
      reduceMotion: reduceMotion ?? cfg.reduceMotion,
      pauseLayout: pauseLayout ?? cfg.pauseLayout,
      backgroundImage: backgroundImage ?? cfg.backgroundImage,
      imageDim: imageDim ?? cfg.imageDim,
      imageBlur: imageBlur ?? cfg.imageBlur,
      imageFit: imageFit ?? cfg.imageFit,
      imageZoom: imageZoom ?? cfg.imageZoom,
      imageX: imageX ?? cfg.imageX,
      imageY: imageY ?? cfg.imageY,
      showStats: showStats ?? cfg.showStats,
      protectionEnabled: running,
    );
  }

  @override
  Future<PermissionStatus> getPermissionStatus() async => PermissionStatus(
    usageAccess: granted,
    overlay: granted,
    notifications: true,
    batteryUnrestricted: battery,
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
    List<String>? customQuotes,
    String? quoteMode,
    List<FavContact>? favContacts,
    List<Hobby>? hobbies,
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
    cfg = _with(
      monitored: monitored,
      pauseSeconds: pauseSeconds,
      graceSeconds: graceSeconds,
      styles: pauseStyles ?? (pauseStyle != null ? [pauseStyle] : null),
      alternativeText: alternativeText,
      customQuotes: customQuotes,
      quoteMode: quoteMode,
      favContacts: favContacts,
      hobbies: hobbies,
      accentColor: accentColor,
      pauseBackground: pauseBackground,
      themeMode: themeMode,
      breathPace: breathPace,
      haptics: haptics,
      reduceMotion: reduceMotion,
      pauseLayout: pauseLayout,
      imageDim: imageDim,
      imageBlur: imageBlur,
      imageFit: imageFit,
      imageZoom: imageZoom,
      imageX: imageX,
      imageY: imageY,
      showStats: showStats,
    );
    return cfg;
  }

  /// What the fake contact picker returns next (null = the user cancelled).
  FavContact? nextPick;
  @override
  Future<FavContact?> pickContact() async => nextPick;

  String? lastHobbyImageSource;
  @override
  Future<String?> saveHobbyImage(String path) async {
    lastHobbyImageSource = path;
    return '/files/hobby_1.jpg';
  }

  String? lastImagePath;
  @override
  Future<PauseConfig> setBackgroundImage(String path) async {
    lastImagePath = path;
    cfg = _with(
      backgroundImage: '/files/pause_bg_1.jpg',
      pauseBackground: 'image',
    );
    return cfg;
  }

  @override
  Future<PauseConfig> clearBackgroundImage() async {
    final wasImage = cfg.pauseBackground == 'image';
    cfg = PauseConfig(
      monitored: cfg.monitored,
      pauseSeconds: cfg.pauseSeconds,
      graceSeconds: cfg.graceSeconds,
      pauseStyle: cfg.pauseStyle,
      pauseStyles: cfg.pauseStyles,
      alternativeText: cfg.alternativeText,
      customQuotes: cfg.customQuotes,
      quoteMode: cfg.quoteMode,
      favContacts: cfg.favContacts,
      hobbies: cfg.hobbies,
      accentColor: cfg.accentColor,
      pauseBackground: wasImage ? 'black' : cfg.pauseBackground,
      themeMode: cfg.themeMode,
      breathPace: cfg.breathPace,
      haptics: cfg.haptics,
      reduceMotion: cfg.reduceMotion,
      pauseLayout: cfg.pauseLayout,
      backgroundImage: '',
      imageDim: cfg.imageDim,
      imageBlur: cfg.imageBlur,
      imageFit: cfg.imageFit,
      imageZoom: cfg.imageZoom,
      imageX: cfg.imageX,
      imageY: cfg.imageY,
      showStats: cfg.showStats,
      protectionEnabled: running,
    );
    return cfg;
  }

  @override
  Future<List<InstalledApp>> getInstalledApps() async => [
    InstalledApp(package: 'com.example.video', label: 'Video', icon: _png),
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
  Future<void> openUsageAccessSettings() async => usageOpened++;
  @override
  Future<void> openOverlaySettings() async {}
  @override
  Future<void> openBatterySettings() async => batteryOpened++;
  int appInfoOpened = 0;
  @override
  Future<void> openAppInfo() async => appInfoOpened++;
  @override
  Future<void> requestNotifications() async {}
}

/// A real 1x1 PNG, so the app list can draw icons in tests.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Future<FakePlatform> pumpApp(
  WidgetTester t, {
  bool granted = true,
  PauseConfig? cfg,
  PhotoPicker? picker,
  bool promptApps = false,
}) async {
  final fake = FakePlatform(granted: granted);
  if (cfg != null) fake.cfg = cfg;
  // Tall enough that every list item is built, so no scrolling is needed.
  t.view.physicalSize = const Size(900, 4800);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  final controller = AppController(fake, photoPicker: picker);
  // The home screen opens "Apps to pause" by itself when none are chosen; most tests skip that.
  controller.appsPrompted = !promptApps;
  controller.batteryPrompted = true;
  await t.pumpWidget(OpenPauseApp(controller: controller));
  await t.pumpAndSettle();
  return fake;
}

Future<void> openTab(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

void main() {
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

  test('a config with no values uses the new mindful defaults', () {
    final c = PauseConfig.fromMap({});
    expect(c.accentColor, 0xFFCFCBF2);
    expect(c.pauseBackground, 'black');
    expect(c.themeMode, 'dark');
    expect(c.pauseLayout, 'full');
    expect(c.backgroundImage, '');
    expect(c.imageDim, 55);
    expect(c.imageBlur, isTrue);
    expect(c.showStats, isTrue);
    expect(c.haptics, isTrue);
    expect(c.reduceMotion, isFalse);
    expect(c.breathPace, 'balanced');
    expect(
      PausePalette.from(accent: 0xFFCFCBF2, background: 'black').bg,
      const Color(0xFF000000),
    );
  });

  testWidgets('the app starts in the black dark theme', (t) async {
    await pumpApp(t);
    final app = t.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(app.darkTheme!.scaffoldBackgroundColor, Colors.black);
  });

  testWidgets('the pause-duration slider saves the seconds and the caption', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    expect(find.byKey(const Key('pauseSecondsSlider')), findsOneWidget);
    expect(
      find.textContaining(
        'You have set a mindful pause of',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await t.drag(
      find.byKey(const Key('pauseSecondsSlider')),
      const Offset(300, 0),
    );
    await t.pumpAndSettle();
    expect(fake.cfg.pauseSeconds, greaterThan(10));
    expect(fake.cfg.pauseSeconds % 5, 0);
    expect(
      find.textContaining(
        '${fake.cfg.pauseSeconds} seconds',
        findRichText: true,
      ),
      findsOneWidget,
    );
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

  testWidgets('the new styles are offered and can be chosen', (t) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_styles');
    await t.tap(find.byKey(const Key('style_lookaway')));
    await t.tap(find.byKey(const Key('style_challenge')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseStyles, ['breathing', 'lookaway', 'challenge']);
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
    expect(fake.cfg.pauseStyles.length, styleCatalog.length);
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
    await t.tap(find.byKey(const Key('style_alternative')));
    await t.pumpAndSettle();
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
    // The preview keeps its ambient glow moving, so pumpAndSettle would never settle.
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('quoteText')), findsOneWidget);
    await t.tap(find.byKey(const Key('pauseGoBack')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('quoteText')), findsNothing);
  });

  testWidgets('appearance: theme mode, accent and background are saved', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_appearance');

    await t.tap(find.text('Light'));
    await t.pumpAndSettle();
    expect(fake.cfg.themeMode, 'light');
    expect(
      t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );

    await t.tap(find.byKey(const Key('accent_ffe07a5f')));
    await t.pumpAndSettle();
    expect(fake.cfg.accentColor, 0xFFE07A5F);

    await t.tap(find.byKey(const Key('bg_charcoal')));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseBackground, 'charcoal');
    final bg = t.widget<PauseBackground>(
      find.descendant(
        of: find.byKey(const Key('pausePreview')),
        matching: find.byType(PauseBackground),
      ),
    );
    expect(bg.palette.bgTop, const Color(0xFF17171B));
    expect(bg.palette.bg, const Color(0xFF050506));
  });

  testWidgets('custom hue slider sets a custom accent colour', (t) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_appearance');
    await t.drag(find.byKey(const Key('hueSlider')), const Offset(150, 0));
    await t.pumpAndSettle();
    expect(fake.cfg.accentColor, isNot(0xFFCFCBF2));
    expect(fake.cfg.accentColor >> 24, 0xFF);
  });

  testWidgets('layout and "show today\'s stats" are saved', (t) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_appearance');
    // Full screen is the default.
    expect(fake.cfg.pauseLayout, 'full');

    await t.tap(find.text('Card'));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseLayout, 'card');

    await t.tap(find.text('Full screen'));
    await t.pumpAndSettle();
    expect(fake.cfg.pauseLayout, 'full');

    expect(fake.cfg.showStats, isTrue);
    await t.tap(find.byKey(const Key('showStatsSwitch')));
    await t.pumpAndSettle();
    expect(fake.cfg.showStats, isFalse);
  });

  testWidgets('motion & feel: pace, haptics and reduce motion are saved', (
    t,
  ) async {
    final fake = await pumpApp(t);
    await openTab(t, 'tab_appearance');

    await t.tap(find.text('Calm'));
    await t.pumpAndSettle();
    expect(fake.cfg.breathPace, 'calm');
    expect(find.text('4 seconds in, 6 seconds out.'), findsOneWidget);

    await t.tap(find.byKey(const Key('hapticsSwitch')));
    await t.pumpAndSettle();
    expect(fake.cfg.haptics, isFalse);

    await t.tap(find.byKey(const Key('reduceMotionSwitch')));
    await t.pumpAndSettle();
    expect(fake.cfg.reduceMotion, isTrue);
  });

  testWidgets(
    'choosing a photo uses it as the background; dim, blur and remove '
    'work',
    (t) async {
      final fake = await pumpApp(t, picker: () async => '/tmp/picked.jpg');
      await openTab(t, 'tab_appearance');
      expect(find.byKey(const Key('dimSlider')), findsNothing);
      expect(find.byKey(const Key('removePhoto')), findsNothing);

      await t.tap(find.byKey(const Key('choosePhoto')));
      await t.pumpAndSettle();
      expect(fake.lastImagePath, '/tmp/picked.jpg');
      expect(fake.cfg.pauseBackground, 'image');
      expect(fake.cfg.backgroundImage, '/files/pause_bg_1.jpg');
      expect(find.byKey(const Key('dimSlider')), findsOneWidget);

      await t.drag(find.byKey(const Key('dimSlider')), const Offset(-200, 0));
      await t.pumpAndSettle();
      expect(fake.cfg.imageDim, lessThan(55));

      expect(fake.cfg.imageBlur, isTrue);
      await t.tap(find.byKey(const Key('blurSwitch')));
      await t.pumpAndSettle();
      expect(fake.cfg.imageBlur, isFalse);

      await t.tap(find.byKey(const Key('removePhoto')));
      await t.pumpAndSettle();
      expect(fake.cfg.backgroundImage, '');
      expect(fake.cfg.pauseBackground, 'black');
      expect(find.byKey(const Key('dimSlider')), findsNothing);
    },
  );

  testWidgets('backing out of the gallery changes nothing', (t) async {
    final fake = await pumpApp(t, picker: () async => null);
    await openTab(t, 'tab_appearance');
    await t.tap(find.byKey(const Key('choosePhoto')));
    await t.pumpAndSettle();
    expect(fake.lastImagePath, isNull);
    expect(fake.cfg.pauseBackground, 'black');
  });
  testWidgets('tapping the photo opens a full-screen editor: pinch to zoom, '
      'drag to move, Fill / Fit / Stretch, Done saves', (t) async {
    final fake = await pumpApp(t, picker: () async => '/tmp/picked.jpg');
    await openTab(t, 'tab_appearance');
    expect(find.byKey(const Key('photoFrame')), findsNothing); // no photo yet

    await t.tap(find.byKey(const Key('choosePhoto')));
    await t.pumpAndSettle();
    expect(fake.cfg.imageFit, 'fill');
    expect(find.text('Fill'), findsOneWidget); // the card's current size
    // The old sliders are gone: sizing happens in the editor.
    expect(find.byKey(const Key('zoomSlider')), findsNothing);

    Future<void> open() async {
      await t.ensureVisible(find.byKey(const Key('photoFrame')));
      await t.tap(find.byKey(const Key('photoFrame')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('photoFramingScreen')), findsOneWidget);
    }

    Future<void> done() async {
      await t.tap(find.byKey(const Key('photoFramingDone')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('photoFramingScreen')), findsNothing);
    }

    // Fit, then Done.
    await open();
    expect(find.text('Pinch to zoom, drag to move'), findsOneWidget);
    await t.tap(find.byKey(const Key('fit_fit')));
    await t.pump();
    expect(find.text('Fit'), findsWidgets);
    await done();
    expect(fake.cfg.imageFit, 'fit');

    // Pinch with two fingers: zooms in and switches to custom.
    await open();
    final a = await t.startGesture(const Offset(300, 300));
    final b = await t.startGesture(const Offset(400, 300));
    await a.moveBy(const Offset(-90, 0));
    await b.moveBy(const Offset(90, 0));
    await t.pump();
    await a.up();
    await b.up();
    await t.pumpAndSettle();
    await done();
    expect(fake.cfg.imageFit, 'custom');
    expect(fake.cfg.imageZoom, greaterThan(150));
    expect(fake.cfg.imageZoom, lessThanOrEqualTo(300));
    final panX = fake.cfg.imageX;

    // Drag with one finger: moves the picture. Dragging left shows more of the right side.
    await open();
    expect(find.textContaining('Custom'), findsWidgets);
    final drag = await t.startGesture(const Offset(400, 300));
    await drag.moveBy(const Offset(-120, 0));
    await t.pump();
    await drag.up();
    await t.pumpAndSettle();
    await done();
    expect(fake.cfg.imageX, greaterThan(panX));
    expect(fake.cfg.imageFit, 'custom');

    // Cancel changes nothing.
    final before = (fake.cfg.imageZoom, fake.cfg.imageX, fake.cfg.imageY);
    await open();
    await t.tap(find.byKey(const Key('fit_stretch')));
    await t.pump();
    await t.tap(find.byKey(const Key('photoFramingCancel')));
    await t.pumpAndSettle();
    expect((fake.cfg.imageZoom, fake.cfg.imageX, fake.cfg.imageY), before);
    expect(fake.cfg.imageFit, 'custom');

    // Fill puts it back: no zoom, centred.
    await open();
    await t.tap(find.byKey(const Key('fit_fill')));
    await t.pump();
    await done();
    expect(fake.cfg.imageFit, 'fill');
    expect(fake.cfg.imageZoom, 100);
    expect(fake.cfg.imageX, 0);
    expect(fake.cfg.imageY, 0);
  });
}
