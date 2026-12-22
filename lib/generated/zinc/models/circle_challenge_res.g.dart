// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_challenge_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleChallengeRes _$CircleChallengeResFromJson(Map<String, dynamic> json) =>
    CircleChallengeRes(
      id: json['id'] as String,
      task: json['task'] as String?,
      status: json['status'] as String?,
      today: json['today'] == null
          ? null
          : TeamTodayRes.fromJson(json['today'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$CircleChallengeResToJson(CircleChallengeRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'task': instance.task,
      'status': instance.status,
      'today': instance.today,
    };
