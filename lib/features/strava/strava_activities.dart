import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Strava's sport types: the name the app shows and the family picture
/// (`assets/sport_art/<family>.svg`). Related sports share a picture; each
/// keeps its own name. A type not listed here, such as one Strava adds
/// later, gets a readable name from its key and the neutral sports icon.
const _activities = <String, (String, String)>{
  'AlpineSki': ('Ski', 'Alpine skiing'),
  'BackcountrySki': ('Ski', 'Backcountry skiing'),
  'Badminton': ('Racket', 'Badminton'),
  'Basketball': ('Court', 'Basketball'),
  'Canoeing': ('Paddle', 'Canoeing'),
  'Cricket': ('Cricket', 'Cricket'),
  'Crossfit': ('Workout', 'CrossFit'),
  'Dance': ('Dance', 'Dance'),
  'EBikeRide': ('Cycle', 'E-bike ride'),
  'Elliptical': ('Step', 'Elliptical'),
  'EMountainBikeRide': ('Cycle', 'E-mountain bike ride'),
  'Golf': ('Golf', 'Golf'),
  'GravelRide': ('Cycle', 'Gravel ride'),
  'Handcycle': ('Wheel', 'Handcycle'),
  'HighIntensityIntervalTraining': ('Workout', 'HIIT workout'),
  'Hike': ('Hike', 'Hike'),
  'IceSkate': ('Skate', 'Ice skating'),
  'InlineSkate': ('Skate', 'Inline skating'),
  'Kayaking': ('Paddle', 'Kayaking'),
  'Kitesurf': ('Sail', 'Kitesurfing'),
  'MountainBikeRide': ('Cycle', 'Mountain bike ride'),
  'NordicSki': ('Ski', 'Nordic skiing'),
  'Padel': ('Racket', 'Padel'),
  'PhysicalTherapy': ('Balance', 'Physical therapy'),
  'Pickleball': ('Racket', 'Pickleball'),
  'Pilates': ('Balance', 'Pilates'),
  'Racquetball': ('Racket', 'Racquetball'),
  'Ride': ('Cycle', 'Ride'),
  'RockClimbing': ('Climb', 'Rock climbing'),
  'RollerSki': ('Ski', 'Roller skiing'),
  'Rowing': ('Row', 'Rowing'),
  'Run': ('Run', 'Run'),
  'Sail': ('Sail', 'Sailing'),
  'Skateboard': ('Skate', 'Skateboarding'),
  'Snowboard': ('Snowboard', 'Snowboarding'),
  'Snowshoe': ('Snowshoe', 'Snowshoeing'),
  'Soccer': ('Soccer', 'Soccer'),
  'Squash': ('Racket', 'Squash'),
  'StairStepper': ('Step', 'Stair stepper'),
  'StandUpPaddling': ('Paddle', 'Stand-up paddling'),
  'Surfing': ('Surf', 'Surfing'),
  'Swim': ('Swim', 'Swim'),
  'TableTennis': ('Racket', 'Table tennis'),
  'Tennis': ('Racket', 'Tennis'),
  'TrailRun': ('Run', 'Trail run'),
  'Velomobile': ('Cycle', 'Velomobile'),
  'VirtualRide': ('Cycle', 'Virtual ride'),
  'VirtualRow': ('Row', 'Virtual rowing'),
  'VirtualRun': ('Run', 'Virtual run'),
  'Volleyball': ('Court', 'Volleyball'),
  'Walk': ('Walk', 'Walk'),
  'WeightTraining': ('Weight', 'Weight training'),
  'Wheelchair': ('Wheel', 'Wheelchair'),
  'Windsurf': ('Sail', 'Windsurfing'),
  'Workout': ('Workout', 'Workout'),
  'Yoga': ('Balance', 'Yoga'),
};

/// Every sport type the app has a name and picture for.
Iterable<String> get knownActivities => _activities.keys;

/// The types most people pick, shown first in this order.
const popularActivities = [
  'Run',
  'TrailRun',
  'Walk',
  'Hike',
  'Ride',
  'Swim',
  'WeightTraining',
  'Workout',
  'Yoga',
];

/// The family picture key for [sportType], or null for an unknown type.
String? activityFamily(String sportType) => _activities[sportType]?.$1;

/// The name the app shows for [sportType]: `HighIntensityIntervalTraining`
/// → `HIIT workout`. An unknown type splits its key into words:
/// `SnowKite` → `Snow kite`.
String activityLabel(String sportType) {
  final known = _activities[sportType]?.$2;
  if (known != null) return known;
  final words = sportType
      .replaceAllMapped(
        RegExp(r'(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])'),
        (_) => ' ',
      )
      .split(' ');
  return [
    words.first,
    for (final w in words.skip(1)) w.length > 1 ? w.toLowerCase() : w,
  ].join(' ');
}

/// [types] in picker order: the popular ones first, then the rest by name.
List<String> orderActivities(Iterable<String> types) {
  final all = types.toSet();
  final rest = all.where((t) => !popularActivities.contains(t)).toList()
    ..sort((a, b) => activityLabel(a).compareTo(activityLabel(b)));
  return [
    for (final p in popularActivities)
      if (all.contains(p)) p,
    ...rest,
  ];
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s-]'), '');

/// Whether [sportType] matches a search: its name or its key contains the
/// query, ignoring case, spaces and hyphens. Cycling types also match "bike".
bool activityMatches(String sportType, String query) {
  final q = _norm(query);
  if (q.isEmpty) return true;
  return [
    sportType,
    activityLabel(sportType),
    if (activityFamily(sportType) == 'Cycle') 'bike',
  ].any((s) => _norm(s).contains(q));
}

/// An activity's family picture in a 40 square with a 10 corner, or the
/// Material sports icon on a plain tile for an unknown type. Decorative:
/// the row reads the activity's name.
class ActivityArt extends StatelessWidget {
  final String sportType;
  const ActivityArt(this.sportType, {super.key});

  @override
  Widget build(BuildContext context) {
    final family = activityFamily(sportType);
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: family != null
            ? SvgPicture.asset(
                'assets/sport_art/$family.svg',
                width: 40,
                height: 40,
                fit: BoxFit.cover,
              )
            : Container(
                width: 40,
                height: 40,
                color: dark ? const Color(0xB81C1C1E) : const Color(0xC7FFFFFF),
                alignment: Alignment.center,
                child: Icon(Icons.sports, size: 24, color: scheme.tertiary),
              ),
      ),
    );
  }
}
