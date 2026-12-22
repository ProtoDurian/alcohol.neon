// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'habit_res.g.dart';

@JsonSerializable()
class HabitRes {
  const HabitRes({
    required this.id,
    required this.version,
    required this.enabled,
    required this.sortOrder,
    required this.paused,
    this.userId,
    this.routineId,
    this.pictureKey,
    this.challengeId,
    this.startsOn,
    this.endsOn,
  });

  factory HabitRes.fromJson(Map<String, Object?> json) =>
      _$HabitResFromJson(json);

  final String id;
  final int version;
  final String? userId;
  final bool enabled;
  final String? routineId;
  final int sortOrder;
  final bool paused;
  final String? pictureKey;
  final String? challengeId;
  final String? startsOn;
  final String? endsOn;

  Map<String, Object?> toJson() => _$HabitResToJson(this);
}
