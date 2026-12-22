// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'create_challenge_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CreateChallengeReq _$CreateChallengeReqFromJson(Map<String, dynamic> json) =>
    CreateChallengeReq(
      circleId: json['circleId'] as String,
      weeks: (json['weeks'] as num).toInt(),
      openToLink: json['openToLink'] as bool,
      habit: ChallengeHabitReq.fromJson(json['habit'] as Map<String, dynamic>),
      task: json['task'] as String?,
      daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      startDate: json['startDate'] as String?,
      teamUserIds: (json['teamUserIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$CreateChallengeReqToJson(CreateChallengeReq instance) =>
    <String, dynamic>{
      'circleId': instance.circleId,
      'task': instance.task,
      'daysOfWeek': instance.daysOfWeek,
      'startDate': instance.startDate,
      'weeks': instance.weeks,
      'teamUserIds': instance.teamUserIds,
      'openToLink': instance.openToLink,
      'habit': instance.habit,
    };
