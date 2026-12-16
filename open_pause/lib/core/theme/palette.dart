import 'package:flutter/material.dart';

/// Accent colours offered in Appearance (ARGB). The first is the default ("Mist": soft lilac,
/// which reads as white-ish on black).
const accentPresets = <(String, int)>[
  ('Mist', 0xFFCFCBF2),
  ('Ice', 0xFFBFD4E6),
  ('Ocean', 0xFF3E7CB1),
  ('Teal', 0xFF2A9D8F),
  ('Forest', 0xFF4C956C),
  ('Sunset', 0xFFE07A5F),
  ('Amber', 0xFFE9A23B),
  ('Rose', 0xFFD6708B),
  ('Violet', 0xFF7C5CBF),
  ('Indigo', 0xFF4F5BD5),
  ('Slate', 0xFF64748B),
];

/// Pause screen backgrounds (without the photo). Must match ConfigStore.BACKGROUNDS in
/// Storage.kt; "navy" is a legacy value that still works but is not offered any more.
const pauseBackgrounds = <(String, String)>[
  ('black', 'Black'),
  ('charcoal', 'Charcoal'),
  ('midnight', 'Midnight'),
  ('dusk', 'Dusk'),
  ('forest', 'Forest'),
  ('tinted', 'Tinted'),
];

Color _tintOf(Color a, double f, int add) {
  int ch(double v) => ((v * 255).round() * f).toInt() + add;
  return Color.fromARGB(255, ch(a.r), ch(a.g), ch(a.b));
}

Color lighten(Color c, double f) => Color.fromARGB(
  255,
  ((c.r * 255) + (255 - c.r * 255) * f).round(),
  ((c.g * 255) + (255 - c.g * 255) * f).round(),
  ((c.b * 255) + (255 - c.b * 255) * f).round(),
);

/// Everything the pause screen needs to know about colour and background. The formulas mirror
/// ConfigStore.pauseColors() in Storage.kt so the Android screen and the in-app preview match.
class PausePalette {
  const PausePalette({
    required this.bg,
    required this.bgTop,
    required this.accent,
    required this.back,
    this.image = '',
    this.dim = 0.55,
    this.blur = true,
    this.fit = 'fill',
    this.zoom = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
  });

  /// Bottom (and base) colour of the background gradient.
  final Color bg;

  /// Top colour of the background gradient.
  final Color bgTop;
  final Color accent;

  /// The calm, encouraged choice ("Go back"): the accent lightened 86% toward white.
  final Color back;

  /// Path of the user's background picture ('' = none).
  final String image;

  /// 0..0.9: how much the picture is darkened.
  final double dim;
  final bool blur;

  /// 'fill', 'fit', 'stretch' or 'custom' (see [PauseBackground]).
  final String fit;

  /// 1..3, used by the 'custom' fit.
  final double zoom;

  /// -1..1, used by the 'custom' fit: -1 shows the left / top edge, 1 the right / bottom edge.
  final double panX;
  final double panY;

  bool get hasImage => image.isNotEmpty;

  /// Dark text on the light "Go back" button.
  Color get onBack => const Color(0xFF0B0B0D);

  /// The dark card of the card layout.
  Color get card => const Color(0xFF121216);

  /// The default look: pure black with a soft lilac accent.
  static const mindful = PausePalette(
    bg: Color(0xFF000000),
    bgTop: Color(0xFF000000),
    accent: Color(0xFFCFCBF2),
    back: Color(0xFFF6F5FD),
  );

  factory PausePalette.from({
    required int accent,
    required String background,
    String image = '',
    int dim = 55,
    bool blur = true,
    String fit = 'fill',
    int zoom = 100,
    int panX = 0,
    int panY = 0,
  }) {
    final a = Color(accent | 0xFF000000);
    Color c(int v) => Color(v);
    final (top, bottom) = switch (background) {
      'charcoal' => (c(0xFF17171B), c(0xFF050506)),
      'midnight' => (c(0xFF14213D), c(0xFF070B16)),
      'dusk' => (c(0xFF2A1B3D), c(0xFF0B0713)),
      'forest' => (c(0xFF14301F), c(0xFF050C08)),
      'tinted' => (_tintOf(a, 0.22, 8), _tintOf(a, 0.08, 4)),
      'navy' => (c(0xFF0F1B2D), c(0xFF0F1B2D)),
      _ => (c(0xFF000000), c(0xFF000000)), // "black" and "image"
    };
    return PausePalette(
      bg: bottom,
      bgTop: top,
      accent: a,
      back: lighten(a, 0.86),
      image: background == 'image' ? image : '',
      dim: (dim.clamp(0, 90)) / 100,
      blur: blur,
      fit: fit,
      zoom: zoom.clamp(100, 300) / 100,
      panX: panX.clamp(-100, 100) / 100,
      panY: panY.clamp(-100, 100) / 100,
    );
  }
}

const _kSurface = Color(0xFF111114);
const _kSurfaceHigh = Color(0xFF17171B);
const _kChip = Color(0xFF24242B);

/// Material 3 theme for the app itself. Dark is the pure-black "mindful" look from the
/// reference; light stays calm and tinted by the accent.
ThemeData buildTheme(Color seed, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final scheme = dark
      ? base.copyWith(
          primary: lighten(seed, 0.86),
          onPrimary: const Color(0xFF0B0B0D),
          primaryContainer: _kChip,
          onPrimaryContainer: Colors.white,
          secondaryContainer: _kChip,
          onSecondaryContainer: Colors.white,
          tertiaryContainer: Color.alphaBlend(
            seed.withValues(alpha: 0.22),
            _kSurface,
          ),
          onTertiaryContainer: Colors.white,
          surface: Colors.black,
          onSurface: Colors.white,
          onSurfaceVariant: const Color(0xFF9B9BA6),
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xFF0C0C0E),
          surfaceContainer: _kSurface,
          surfaceContainerHigh: _kSurfaceHigh,
          surfaceContainerHighest: _kChip,
          outline: const Color(0xFF4A4A52),
          outlineVariant: const Color(0xFF26262B),
        )
      : base;

  final border = dark
      ? Colors.white.withValues(alpha: 0.09)
      : scheme.outlineVariant.withValues(alpha: 0.6);
  final pill = const StadiumBorder();

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? Colors.black
        : Color.alphaBlend(
            scheme.primary.withValues(alpha: 0.04),
            scheme.surface,
          ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: dark ? _kSurface : scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: border),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, space: 1),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: border),
      selectedColor: dark ? _kChip : scheme.primaryContainer,
      backgroundColor: Colors.transparent,
      labelStyle: TextStyle(
        color: scheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      showCheckmark: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: dark ? Colors.black : scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: dark ? _kChip : scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 56),
        shape: pill,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 56),
        shape: pill,
        side: BorderSide(color: dark ? Colors.white24 : scheme.outline),
        foregroundColor: scheme.onSurface,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: pill,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: border)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? (dark ? _kChip : scheme.primaryContainer)
              : Colors.transparent,
        ),
        foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: scheme.primary,
      inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.14),
      thumbColor: scheme.primary,
      overlayColor: scheme.primary.withValues(alpha: 0.12),
      showValueIndicator: ShowValueIndicator.never,
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: border),
      ),
    ),
  );
}

ThemeMode themeModeFrom(String s) => switch (s) {
  'light' => ThemeMode.light,
  'dark' => ThemeMode.dark,
  _ => ThemeMode.system,
};
