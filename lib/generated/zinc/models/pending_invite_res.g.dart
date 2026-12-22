// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pending_invite_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PendingInviteRes _$PendingInviteResFromJson(Map<String, dynamic> json) =>
    PendingInviteRes(
      id: json['id'] as String,
      invitee: UserRefRes.fromJson(json['invitee'] as Map<String, dynamic>),
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      challengeId: json['challengeId'] as String?,
    );

Map<String, dynamic> _$PendingInviteResToJson(PendingInviteRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'invitee': instance.invitee,
      'challengeId': instance.challengeId,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
