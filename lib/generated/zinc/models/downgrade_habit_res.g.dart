// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'downgrade_habit_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DowngradeHabitRes _$DowngradeHabitResFromJson(Map<String, dynamic> json) =>
    DowngradeHabitRes(
      habitId: json['habitId'] as String,
      keep: json['keep'] as bool,
      currentStreak: (json['currentStreak'] as num).toInt(),
      task: json['task'] as String?,
      suspendedProof: json['suspendedProof'] as String?,
    );

Map<String, dynamic> _$DowngradeHabitResToJson(DowngradeHabitRes instance) =>
    <String, dynamic>{
      'habitId': instance.habitId,
      'task': instance.task,
      'keep': instance.keep,
      'currentStreak': instance.currentStreak,
      'suspendedProof': instance.suspendedProof,
    };
