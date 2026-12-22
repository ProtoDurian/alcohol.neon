// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_challenge_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinChallengeRes _$JoinChallengeResFromJson(Map<String, dynamic> json) =>
    JoinChallengeRes(
      id: json['id'] as String,
      weeks: (json['weeks'] as num).toInt(),
      checks: (json['checks'] as num).toInt(),
      joinDeadline: DateTime.parse(json['joinDeadline'] as String),
      isJoined: json['isJoined'] as bool,
      task: json['task'] as String?,
      daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      participants: (json['participants'] as List<dynamic>?)
          ?.map((e) => UserRefRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$JoinChallengeResToJson(JoinChallengeRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'task': instance.task,
      'daysOfWeek': instance.daysOfWeek,
      'startDate': instance.startDate,
      'endDate': instance.endDate,
      'weeks': instance.weeks,
      'checks': instance.checks,
      'joinDeadline': instance.joinDeadline.toIso8601String(),
      'participants': instance.participants,
      'isJoined': instance.isJoined,
    };
