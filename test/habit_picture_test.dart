// Habit pictures: the name suggestion follows the UX doc's word table, a
// habit with no saved key shows its name's match, and an unknown key shows
// Default. Every key ships as an asset.
import 'dart:io';

import 'package:alcohol_neon/features/habit/habit_picture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('suggestPicture', () {
    // The UX doc's tested names, including the ones where an earlier table
    // row must win over a later one.
    const cases = {
      'Walk the dog': 'dog',
      'No phone before bed': 'offline',
      'runs': 'run',
      'Jog 5K!': 'run',
      'workouts': 'gym',
      'Lift weights': 'gym',
      'Mindfulness': 'meditate',
      'Stretch before bed': 'stretch',
      'Walk 10k steps': 'walk',
      'Walk after lunch': 'walk',
      'Read before bed': 'read',
      'Read 10 pages': 'read',
      'Drink water at lunch': 'water',
      'Practise drums': 'music',
      'Wake at 6': 'wake',
      'Cook dinner': 'cook',
      'Plan brunch': 'default',
    };
    for (final MapEntry(key: name, value: picture) in cases.entries) {
      test('"$name" suggests $picture', () {
        expect(suggestPicture(name), picture);
      });
    }

    test('matches whole words only, not parts of words', () {
      // "brunch" holds "lunch", "steps" is a word but "stepson" isn't.
      expect(suggestPicture('Plan brunch'), 'default');
      expect(suggestPicture('Call my stepson'), 'default');
      expect(suggestPicture('Bedazzle a jacket'), 'default');
    });

    test('strips one final s only', () {
      // "runss" would be "runs" after one strip: no match.
      expect(suggestPicture('runss'), 'default');
    });

    test('an empty name suggests Default', () {
      expect(suggestPicture(''), 'default');
      expect(suggestPicture('  !! '), 'default');
    });
  });

  group('shownPicture', () {
    test('a known saved key wins over the name', () {
      expect(shownPicture('gym', 'Read 10 pages'), 'gym');
    });

    test('no saved key shows the name match', () {
      expect(shownPicture(null, 'Walk the dog'), 'dog');
      expect(shownPicture('', 'Evening run'), 'run');
    });

    test('an unknown key shows Default, never a guess from the name', () {
      expect(shownPicture('surfing', 'Evening run'), 'default');
    });
  });

  test('every picture has an asset that pubspec registers; Default is '
      'Wisp', () {
    expect(habitPictureKeys, hasLength(17));
    expect(habitPictureKeys.toSet(), hasLength(17));
    expect(habitPictureKeys.last, defaultPictureKey);
    for (final key in habitPictureKeys) {
      final picture = pictureByKey(key);
      expect(picture, isNotNull, reason: key);
      final file = File(picture!.asset);
      expect(file.existsSync(), isTrue, reason: picture.asset);
      if (key == defaultPictureKey) continue;
      expect(file.readAsStringSync(), startsWith('<svg'), reason: key);
    }
    expect(
      pictureByKey(defaultPictureKey)!.asset,
      'assets/brand/wisp/sit.webp',
    );
    final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as Map;
    final assets = (pubspec['flutter'] as Map)['assets'] as List;
    expect(assets, containsAll(['assets/habit_art/', 'assets/brand/wisp/']));
  });
}
