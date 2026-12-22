// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invite_circle_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

InviteCircleReq _$InviteCircleReqFromJson(Map<String, dynamic> json) =>
    InviteCircleReq(
      userIds: (json['userIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      challengeId: json['challengeId'] as String?,
    );

Map<String, dynamic> _$InviteCircleReqToJson(InviteCircleReq instance) =>
    <String, dynamic>{
      'userIds': instance.userIds,
      'challengeId': instance.challengeId,
    };
