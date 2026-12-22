// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_challenge_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinChallengeReq _$JoinChallengeReqFromJson(Map<String, dynamic> json) =>
    JoinChallengeReq(
      habit: ChallengeHabitReq.fromJson(json['habit'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$JoinChallengeReqToJson(JoinChallengeReq instance) =>
    <String, dynamic>{'habit': instance.habit};
