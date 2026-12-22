// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_challenge_part_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinChallengePartReq _$JoinChallengePartReqFromJson(
  Map<String, dynamic> json,
) => JoinChallengePartReq(
  habit: ChallengeHabitReq.fromJson(json['habit'] as Map<String, dynamic>),
  challengeId: json['challengeId'] as String?,
);

Map<String, dynamic> _$JoinChallengePartReqToJson(
  JoinChallengePartReq instance,
) => <String, dynamic>{
  'challengeId': instance.challengeId,
  'habit': instance.habit,
};
