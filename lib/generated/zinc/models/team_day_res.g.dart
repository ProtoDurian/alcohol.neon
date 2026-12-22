// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'team_day_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TeamDayRes _$TeamDayResFromJson(Map<String, dynamic> json) => TeamDayRes(
  done: (json['done'] as num).toInt(),
  taking: (json['taking'] as num).toInt(),
  date: json['date'] as String?,
  members: (json['members'] as List<dynamic>?)
      ?.map((e) => MemberDayRes.fromJson(e as Map<String, dynamic>))
      .toList(),
  message: json['message'] as String?,
);

Map<String, dynamic> _$TeamDayResToJson(TeamDayRes instance) =>
    <String, dynamic>{
      'date': instance.date,
      'done': instance.done,
      'taking': instance.taking,
      'members': instance.members,
      'message': instance.message,
    };
