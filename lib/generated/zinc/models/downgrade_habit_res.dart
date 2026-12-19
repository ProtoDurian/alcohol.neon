// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'downgrade_habit_res.g.dart';

@JsonSerializable()
class DowngradeHabitRes {
  const DowngradeHabitRes({
    required this.habitId,
    required this.keep,
    required this.currentStreak,
    this.task,
    this.suspendedProof,
  });

  factory DowngradeHabitRes.fromJson(Map<String, Object?> json) =>
      _$DowngradeHabitResFromJson(json);

  final String habitId;
  final String? task;
  final bool keep;
  final int currentStreak;
  final String? suspendedProof;

  Map<String, Object?> toJson() => _$DowngradeHabitResToJson(this);
}
