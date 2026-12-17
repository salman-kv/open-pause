import 'package:flutter/material.dart';

/// One pause style as shown in the app. Ids must match PauseStyles in Storage.kt.
class StyleInfo {
  const StyleInfo(this.id, this.label, this.icon, this.blurb);
  final String id;
  final String label;
  final IconData icon;
  final String blurb;
}

const styleCatalog = <StyleInfo>[
  StyleInfo(
    'breathing',
    'Breathing',
    Icons.air,
    'A slow breathing circle while the countdown runs.',
  ),
  StyleInfo(
    'box',
    'Box breathing',
    Icons.crop_square_rounded,
    'In, hold, out, hold: four seconds each.',
  ),
  StyleInfo(
    'quiet',
    'Quiet countdown',
    Icons.timer_outlined,
    'Just a calm number counting down.',
  ),
  StyleInfo(
    'intent',
    'Ask my intent',
    Icons.help_outline_rounded,
    'Say why you are opening the app first.',
  ),
  StyleInfo(
    'timecheck',
    'Time check',
    Icons.insights_rounded,
    'How often you opened the app today.',
  ),
  StyleInfo(
    'hold',
    'Hold to continue',
    Icons.fingerprint_rounded,
    'Press and hold a ring for 3 seconds.',
  ),
  StyleInfo(
    'quote',
    'Quote',
    Icons.format_quote_rounded,
    'A short thought, different each time.',
  ),
  StyleInfo(
    'alternative',
    'My alternative',
    Icons.lightbulb_outline_rounded,
    'Your own "do this instead" line.',
  ),
  StyleInfo(
    'lookaway',
    'Look away',
    Icons.visibility_outlined,
    'Rest your eyes: look far away for 20 seconds.',
  ),
  StyleInfo(
    'challenge',
    'Tiny challenge',
    Icons.calculate_outlined,
    'Solve a quick sum to continue.',
  ),
  StyleInfo(
    'call',
    'Call someone',
    Icons.call_rounded,
    'Offers the people you love; tap one to call.',
  ),
  StyleInfo(
    'hobby',
    'Do something I love',
    Icons.interests_rounded,
    'Suggests your hobbies instead of the app.',
  ),
];

StyleInfo styleById(String id) => styleCatalog.firstWhere(
  (s) => s.id == id,
  orElse: () => styleCatalog.first,
);

/// Kept for older call sites and tests: (id, label).
final pauseStyles = [for (final s in styleCatalog) (s.id, s.label)];
