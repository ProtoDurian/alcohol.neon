// Strava activities: the 56 names and family pictures from the round 2 UX
// notes, the picker order, the on-device search, and the fallback for a
// type the app doesn't know.
import 'dart:io';

import 'package:alcohol_neon/features/strava/strava_activities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('names all 56 Strava types', () {
    expect(knownActivities.length, 56);
    expect(activityLabel('Crossfit'), 'CrossFit');
    expect(activityLabel('EMountainBikeRide'), 'E-mountain bike ride');
    expect(activityLabel('StandUpPaddling'), 'Stand-up paddling');
    expect(activityLabel('VirtualRow'), 'Virtual rowing');
    expect(activityLabel('Sail'), 'Sailing');
  });

  test('every family picture ships as an asset that pubspec registers', () {
    final families = {for (final t in knownActivities) activityFamily(t)!};
    expect(families.length, 25);
    for (final f in families) {
      expect(File('assets/sport_art/$f.svg').existsSync(), isTrue, reason: f);
    }
    final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as Map;
    expect(
      (pubspec['flutter'] as Map)['assets'],
      contains('assets/sport_art/'),
    );
  });

  test('an unknown type keeps a readable name and no family', () {
    expect(activityFamily('SnowKite'), isNull);
    expect(activityLabel('SnowKite'), 'Snow kite');
  });

  test('orders the popular 9 first, then the rest by name', () {
    final order = orderActivities([
      'Yoga',
      'Badminton',
      'AlpineSki',
      'Run',
      'Crossfit',
      'TrailRun',
    ]);
    expect(order, [
      'Run',
      'TrailRun',
      'Yoga',
      'AlpineSki',
      'Badminton',
      'Crossfit',
    ]);
    // Sorted by the shown name, not the key: "HIIT workout" goes under H.
    expect(orderActivities(['Hike', 'HighIntensityIntervalTraining', 'Golf']), [
      'Hike',
      'Golf',
      'HighIntensityIntervalTraining',
    ]);
  });

  group('search', () {
    List<String> find(String q) => [
      for (final t in knownActivities)
        if (activityMatches(t, q)) t,
    ];

    test('"run" finds Run, Trail run and Virtual run', () {
      expect(find('run').toSet(), {'Run', 'TrailRun', 'VirtualRun'});
    });

    test('"chess" finds nothing', () {
      expect(find('chess'), isEmpty);
    });

    test('"bike" finds every cycling type', () {
      expect(find('bike').toSet(), {
        'EBikeRide',
        'EMountainBikeRide',
        'GravelRide',
        'MountainBikeRide',
        'Ride',
        'Velomobile',
        'VirtualRide',
      });
    });

    test('ignores case, spaces and hyphens', () {
      for (final q in ['e-bike', 'E bike', 'EBIKE']) {
        expect(find(q), contains('EBikeRide'), reason: q);
      }
      expect(find('standup'), ['StandUpPaddling']);
      expect(find('hiit'), ['HighIntensityIntervalTraining']);
      // The original key also matches.
      expect(find('weighttr'), ['WeightTraining']);
    });
  });
}
