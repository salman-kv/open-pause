import 'package:flutter/material.dart';

/// Accent colours offered in Appearance (ARGB). The first is the default.
const accentPresets = <(String, int)>[
  ('Ocean', 0xFF3E7CB1),
  ('Teal', 0xFF2A9D8F),
  ('Forest', 0xFF4C956C),
  ('Sunset', 0xFFE07A5F),
  ('Amber', 0xFFE9A23B),
  ('Rose', 0xFFD6708B),
  ('Violet', 0xFF7C5CBF),
  ('Indigo', 0xFF4F5BD5),
  ('Slate', 0xFF64748B),
  ('Graphite', 0xFF3A3F47),
];

/// Pause screen backgrounds. Must match ConfigStore.BACKGROUNDS in Storage.kt.
const pauseBackgrounds = <(String, String)>[
  ('navy', 'Navy'),
  ('tinted', 'Tinted'),
  ('black', 'Black'),
];

/// The three colours of a pause screen. The formulas mirror ConfigStore.pauseColors() in
/// Storage.kt so the Android screen and the in-app preview look the same.
class PausePalette {
  const PausePalette({
    required this.bg,
    required this.accent,
    required this.back,
  });

  final Color bg;
  final Color accent;

  /// The calm, encouraged choice ("Go back"): a light tint of the accent.
  final Color back;

  static const navy = PausePalette(
    bg: Color(0xFF0F1B2D),
    accent: Color(0xFF3E7CB1),
    back: Color(0xFF81B29A),
  );

  factory PausePalette.from({required int accent, required String background}) {
    final a = Color(accent | 0xFF000000);
    final r = (a.r * 255).round(),
        g = (a.g * 255).round(),
        b = (a.b * 255).round();
    final bg = switch (background) {
      'black' => Colors.black,
      'tinted' => Color.fromARGB(
        255,
        (r * 0.16).toInt() + 6,
        (g * 0.16).toInt() + 6,
        (b * 0.16).toInt() + 6,
      ),
      _ => const Color(0xFF0F1B2D),
    };
    int tint(int c) => (c + (255 - c) * 0.55).toInt();
    return PausePalette(
      bg: bg,
      accent: a,
      back: Color.fromARGB(255, tint(r), tint(g), tint(b)),
    );
  }
}

/// Material 3 theme for the app itself, built from the user's accent.
ThemeData buildTheme(Color seed, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final dark = brightness == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? scheme.surface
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
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: dark ? 0.35 : 0.6),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: dark
          ? scheme.surfaceContainer
          : scheme.surfaceContainerLowest,
      indicatorColor: scheme.primaryContainer,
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
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

ThemeMode themeModeFrom(String s) => switch (s) {
  'light' => ThemeMode.light,
  'dark' => ThemeMode.dark,
  _ => ThemeMode.system,
};
