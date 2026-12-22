// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'challenge_habit_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChallengeHabitReq _$ChallengeHabitReqFromJson(Map<String, dynamic> json) =>
    ChallengeHabitReq(
      timezone: json['timezone'] as String?,
      habitTime: json['habitTime'] as String?,
      notificationTime: json['notificationTime'] as String?,
      stake: json['stake'] as String?,
      charityId: json['charityId'] as String?,
    );

Map<String, dynamic> _$ChallengeHabitReqToJson(ChallengeHabitReq instance) =>
    <String, dynamic>{
      'timezone': instance.timezone,
      'habitTime': instance.habitTime,
      'notificationTime': instance.notificationTime,
      'stake': instance.stake,
      'charityId': instance.charityId,
    };
