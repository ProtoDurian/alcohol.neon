// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinReq _$JoinReqFromJson(Map<String, dynamic> json) => JoinReq(
  inviteId: json['inviteId'] as String?,
  code: json['code'] as String?,
  challenge: JoinChallengePartReq.fromJson(
    json['challenge'] as Map<String, dynamic>,
  ),
);

Map<String, dynamic> _$JoinReqToJson(JoinReq instance) => <String, dynamic>{
  'inviteId': instance.inviteId,
  'code': instance.code,
  'challenge': instance.challenge,
};
