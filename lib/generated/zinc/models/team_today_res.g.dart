// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'team_today_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TeamTodayRes _$TeamTodayResFromJson(Map<String, dynamic> json) => TeamTodayRes(
  done: (json['done'] as num).toInt(),
  taking: (json['taking'] as num).toInt(),
  date: json['date'] as String?,
);

Map<String, dynamic> _$TeamTodayResToJson(TeamTodayRes instance) =>
    <String, dynamic>{
      'date': instance.date,
      'done': instance.done,
      'taking': instance.taking,
    };
