import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// One of the 17 habit pictures: its key (saved by zinc as `pictureKey`, and
/// the file name under `assets/habit_art/`), its name in the picker, and the
/// whole words in a habit name that suggest it.
class HabitPicture {
  final String key;
  final String label;
  final List<String> words;
  const HabitPicture(this.key, this.label, [this.words = const []]);

  /// Default is Wisp with his butterfly; every other picture is an SVG.
  String get asset => key == defaultPictureKey
      ? 'assets/brand/wisp/sit.webp'
      : 'assets/habit_art/$key.svg';
}

const defaultPictureKey = 'default';

/// The Default tile's green, behind Wisp.
const _defaultTile = Color(0xFF94B9A6);

/// The suggestion table, in the UX doc's order: the first row with a word in
/// the name wins, so "Walk the dog" is a Dog walk, not a Walk.
const _rules = <HabitPicture>[
  HabitPicture('dog', 'Dog walk', ['dog', 'pup', 'puppy']),
  HabitPicture('offline', 'No phone', [
    'phone',
    'offline',
    'unplug',
    'scrolling',
    'screen',
  ]),
  HabitPicture('run', 'Run', [
    'run',
    'running',
    'jog',
    'jogging',
    'sprint',
    '5k',
    'marathon',
  ]),
  HabitPicture('gym', 'Gym', [
    'gym',
    'workout',
    'weight',
    'strength',
    'lift',
    'lifting',
  ]),
  HabitPicture('meditate', 'Meditate', [
    'meditate',
    'meditation',
    'mindfulness',
    'breathe',
    'breathing',
  ]),
  HabitPicture('study', 'Study', [
    'study',
    'studying',
    'learn',
    'learning',
    'homework',
    'lesson',
  ]),
  HabitPicture('stretch', 'Stretch', [
    'stretch',
    'stretching',
    'yoga',
    'mobility',
    'pilates',
  ]),
  HabitPicture('clean', 'Clean', [
    'clean',
    'cleaning',
    'tidy',
    'sweep',
    'vacuum',
    'laundry',
  ]),
  HabitPicture('walk', 'Walk', [
    'walk',
    'walking',
    'hike',
    'hiking',
    'stroll',
    'step',
  ]),
  HabitPicture('read', 'Read', ['read', 'reading', 'book', 'chapter', 'page']),
  HabitPicture('water', 'Water', ['drink', 'water', 'hydrate', 'hydration']),
  HabitPicture('journal', 'Journal', [
    'journal',
    'journaling',
    'diary',
    'write',
    'writing',
    'gratitude',
  ]),
  HabitPicture('music', 'Music', [
    'music',
    'piano',
    'guitar',
    'violin',
    'sing',
    'singing',
    'drum',
  ]),
  HabitPicture('wake', 'Wake early', ['wake', 'waking', 'sunrise', 'alarm']),
  HabitPicture('sleep', 'Sleep', [
    'sleep',
    'sleeping',
    'bed',
    'bedtime',
    'nap',
  ]),
  HabitPicture('cook', 'Cook', [
    'cook',
    'cooking',
    'bake',
    'baking',
    'meal',
    'dinner',
    'lunch',
  ]),
];

/// The picker's order, Default last.
const habitPictureKeys = [
  'walk',
  'read',
  'water',
  'journal',
  'run',
  'gym',
  'sleep',
  'meditate',
  'study',
  'stretch',
  'cook',
  'offline',
  'dog',
  'music',
  'clean',
  'wake',
  defaultPictureKey,
];

final Map<String, HabitPicture> _byKey = {
  for (final p in _rules) p.key: p,
  defaultPictureKey: const HabitPicture(defaultPictureKey, 'Sloth'),
};

/// The picture for [key], or null when this app doesn't know the key.
HabitPicture? pictureByKey(String? key) => _byKey[key];

final _splitter = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// The picture a habit name suggests: whole words, any case, each also
/// checked without one final "s"; the first matching table row wins; no match
/// is [defaultPictureKey].
String suggestPicture(String name) {
  final words = <String>{};
  for (final w in name.toLowerCase().split(_splitter)) {
    if (w.isEmpty) continue;
    words.add(w);
    if (w.endsWith('s')) words.add(w.substring(0, w.length - 1));
  }
  for (final rule in _rules) {
    if (rule.words.any(words.contains)) return rule.key;
  }
  return defaultPictureKey;
}

/// The picture to show for a habit's saved [key]: no key shows the name's
/// match (not saved until the user saves Edit); a key this app doesn't know
/// shows Default, never a guess.
String shownPicture(String? key, String? name) {
  if (key == null || key.isEmpty) return suggestPicture(name ?? '');
  return _byKey.containsKey(key) ? key : defaultPictureKey;
}

/// A habit picture, clipped to a rounded square. Decorative: screen readers
/// skip it and read the habit's name instead.
class HabitArt extends StatelessWidget {
  final String pictureKey;
  final double size;
  final double radius;
  const HabitArt(
    this.pictureKey, {
    super.key,
    this.size = 52,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final picture = _byKey[pictureKey] ?? _byKey[defaultPictureKey]!;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: picture.key == defaultPictureKey
            ? Container(
                width: size,
                height: size,
                color: _defaultTile,
                // The whole of Wisp, so the butterfly stays in the tile.
                padding: EdgeInsets.all(size * 0.07),
                child: Image.asset(picture.asset, fit: BoxFit.contain),
              )
            : SvgPicture.asset(
                picture.asset,
                width: size,
                height: size,
                fit: BoxFit.cover,
              ),
      ),
    );
  }
}
