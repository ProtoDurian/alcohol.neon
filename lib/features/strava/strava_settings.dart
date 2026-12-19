import 'dart:convert';

import 'strava_activities.dart';

/// The proof plugin key zinc uses for Strava.
const stravaPluginKey = 'strava';

/// The sport types the Strava manifest's settingsSchema allows
/// (`properties.sportTypes.items.enum`), popular ones first, then by name. Empty when the
/// schema can't be read.
List<String> sportTypesFromSchema(String? schemaJson) {
  if (schemaJson == null || schemaJson.isEmpty) return const [];
  try {
    final schema = jsonDecode(schemaJson);
    final values =
        schema['properties']['sportTypes']['items']['enum'] as List<dynamic>;
    return orderActivities(values.whereType<String>());
  } catch (_) {
    return const [];
  }
}

/// A binding's settings JSON → its sport types (empty when unreadable).
List<String> sportTypesFromSettings(String? settingsJson) {
  if (settingsJson == null || settingsJson.isEmpty) return const [];
  try {
    final raw = jsonDecode(settingsJson)['sportTypes'] as List<dynamic>;
    return raw.whereType<String>().toList();
  } catch (_) {
    return const [];
  }
}

/// The settings JSON string zinc expects, e.g. `{"sportTypes":["Run"]}`.
String encodeStravaSettings(Iterable<String> sportTypes) =>
    jsonEncode({'sportTypes': sportTypes.toList()});

/// The name the app shows for a Strava sport type, such as `E-bike ride`.
String sportTypeLabel(String sportType) => activityLabel(sportType);
