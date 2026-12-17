/// Ready-made hobbies for the "Do something you love" style, with the emoji shown beside them.
/// Keep the names in step with Hobbies in PauseModules.kt.
const hobbyPresets = <String, String>{
  'Driving': '🚗',
  'Riding': '🏍️',
  'Games': '🎮',
  'Drawing': '🎨',
  'Reading': '📖',
  'Walking': '🚶',
  'Music': '🎵',
  'Cooking': '🍳',
  'Workout': '🏋️',
  'Meditation': '🧘',
  'Photography': '📷',
  'Writing': '✍️',
};

/// More ideas, offered on the Hobbies screen. One tap adds one.
const hobbySuggestions = <String, String>{
  'Stretching': '🤸',
  'Journaling': '📓',
  'Cycling': '🚴',
  'Swimming': '🏊',
  'Running': '🏃',
  'Chess': '♟️',
  'Guitar': '🎸',
  'Singing': '🎤',
  'Baking': '🍪',
  'Gardening': '🌱',
  'Podcast': '🎧',
  'Learn a language': '🗣️',
  'Tidy up': '🧹',
  'Call a friend': '📞',
  'Fresh air': '🌿',
  'Dance': '💃',
  'Puzzle': '🧩',
  'Knitting': '🧶',
};

/// The emoji for a hobby name (any case); a sparkle for the user's own hobbies.
String hobbyEmoji(String name) {
  final n = name.trim().toLowerCase();
  for (final e in [...hobbyPresets.entries, ...hobbySuggestions.entries]) {
    if (e.key.toLowerCase() == n) return e.value;
  }
  return '✨';
}
