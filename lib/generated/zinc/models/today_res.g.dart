// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'today_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TodayRes _$TodayResFromJson(Map<String, dynamic> json) => TodayRes(
  done: (json['done'] as num).toInt(),
  taking: (json['taking'] as num).toInt(),
  date: json['date'] as String?,
  members: (json['members'] as List<dynamic>?)
      ?.map((e) => MemberTodayRes.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$TodayResToJson(TodayRes instance) => <String, dynamic>{
  'date': instance.date,
  'done': instance.done,
  'taking': instance.taking,
  'members': instance.members,
};
