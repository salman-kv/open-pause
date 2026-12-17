import 'dart:math' as math;

/// A small library of short original sayings, grouped by theme. The "Generate" button in the
/// quotes screen draws from it, so a fresh suggestion is one tap away. Nothing here needs a
/// network connection, and nothing is sent anywhere.
const quoteLibrary = <String, List<String>>{
  'Calm': [
    'Nothing here is urgent. Breathe first.',
    'A slow breath is a small act of freedom.',
    'You are allowed to take a minute.',
    'Quiet is not empty. It is where you hear yourself.',
    'Let the next minute be unhurried.',
    'Soft shoulders, slow breath, open hands.',
    'Not every notification deserves your nervous system.',
    'Stillness is also progress.',
  ],
  'Focus': [
    'What you pay attention to grows.',
    'One thing, done well, beats ten things started.',
    'Your attention is the most valuable thing you own.',
    'Do less, but better.',
    'Busy is not the same as important.',
    'Protect the hour you meant to use well.',
    'Where your attention goes, your day goes.',
    'Begin with what matters, and the rest gets smaller.',
  ],
  'Gratitude': [
    'Look up. This moment is the one you are living.',
    'Someone you love is a call away.',
    'Be where your feet are.',
    'What went well today? Start there.',
    'Enough is a lovely place to rest.',
    'The best things are rarely on a feed.',
    'Notice three good things in the room you are in.',
    'Real life is happening just past the screen.',
  ],
  'Self-control': [
    'Is this how you want to spend the next ten minutes?',
    'Wanting it and needing it are different feelings.',
    'The urge passes whether you scroll or not.',
    'Small choices, repeated, become who you are.',
    'You do not have to follow every impulse.',
    'Future you is watching what you do now.',
    'A pause is a choice, and you just made it.',
    'Decide first, then open the app.',
  ],
};

/// Every theme name, in display order.
List<String> get quoteThemes => quoteLibrary.keys.toList();

/// A quote from the library that is not in [exclude]. Uses [theme] when given, otherwise any
/// theme. Returns null when everything in that selection is already taken.
String? generateQuote(
  math.Random random,
  Set<String> exclude, {
  String? theme,
}) {
  final pool = [
    for (final e in quoteLibrary.entries)
      if (theme == null || e.key == theme) ...e.value,
  ].where((q) => !exclude.contains(q)).toList();
  if (pool.isEmpty) return null;
  return pool[random.nextInt(pool.length)];
}
