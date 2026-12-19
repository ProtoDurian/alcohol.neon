// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'keep_habits_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

KeepHabitsRes _$KeepHabitsResFromJson(Map<String, dynamic> json) =>
    KeepHabitsRes(
      habitIds: (json['habitIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$KeepHabitsResToJson(KeepHabitsRes instance) =>
    <String, dynamic>{'habitIds': instance.habitIds};
