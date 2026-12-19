// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'keep_habits_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

KeepHabitsReq _$KeepHabitsReqFromJson(Map<String, dynamic> json) =>
    KeepHabitsReq(
      habitIds: (json['habitIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$KeepHabitsReqToJson(KeepHabitsReq instance) =>
    <String, dynamic>{'habitIds': instance.habitIds};
