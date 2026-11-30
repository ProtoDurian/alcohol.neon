import 'package:flutter/material.dart';

/// Words in a habit's name and the icon they pick, first match first.
const _byWord = <(List<String>, IconData)>[
  (['run', 'jog', 'sprint'], Icons.directions_run_rounded),
  (['walk', 'steps', 'hike', 'stroll'], Icons.directions_walk_rounded),
  (['gym', 'lift', 'workout', 'weights', 'push'], Icons.fitness_center_rounded),
  (['cycl', 'bike', 'ride'], Icons.directions_bike_rounded),
  (['swim'], Icons.pool_rounded),
  (['yoga', 'stretch', 'meditat', 'breath'], Icons.self_improvement_rounded),
  (['read', 'book', 'page', 'chapter'], Icons.menu_book_rounded),
  (['journal', 'write', 'diary', 'draft'], Icons.edit_rounded),
  (['study', 'learn', 'lesson', 'course'], Icons.school_rounded),
  (['water', 'drink', 'hydrat'], Icons.water_drop_rounded),
  (['sleep', 'bed'], Icons.bedtime_rounded),
  (['wake'], Icons.wb_sunny_rounded),
  (['cook', 'meal', 'eat', 'food'], Icons.restaurant_rounded),
  (['clean', 'tidy', 'laundry'], Icons.cleaning_services_rounded),
  (['floss', 'teeth', 'shower', 'skin'], Icons.clean_hands_rounded),
  (['code', 'program'], Icons.code_rounded),
  (['music', 'piano', 'guitar', 'practi'], Icons.music_note_rounded),
  (['call', 'phone'], Icons.call_rounded),
  (['save', 'budget', 'money'], Icons.savings_rounded),
];

/// A habit's icon, guessed from its name: "Morning run" runs, "Read 10
/// pages" is a book. A name that says nothing falls back to how the habit is
/// proven. zinc doesn't store an icon yet; when it does, prefer that and
/// keep this as the fallback.
IconData habitIcon(String? name, String? proof) {
  final lower = (name ?? '').toLowerCase();
  for (final (words, icon) in _byWord) {
    if (words.any(lower.contains)) return icon;
  }
  return switch (proof) {
    'strava' => Icons.directions_run_rounded,
    'nfc' => Icons.nfc_rounded,
    _ => Icons.task_alt_rounded,
  };
}
