// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_invite_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleInviteRes _$CircleInviteResFromJson(Map<String, dynamic> json) =>
    CircleInviteRes(
      id: json['id'] as String,
      circleId: json['circleId'] as String,
      inviter: UserRefRes.fromJson(json['inviter'] as Map<String, dynamic>),
      invitee: UserRefRes.fromJson(json['invitee'] as Map<String, dynamic>),
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      circleName: json['circleName'] as String?,
      challengeId: json['challengeId'] as String?,
    );

Map<String, dynamic> _$CircleInviteResToJson(CircleInviteRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'circleId': instance.circleId,
      'circleName': instance.circleName,
      'inviter': instance.inviter,
      'invitee': instance.invitee,
      'challengeId': instance.challengeId,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
