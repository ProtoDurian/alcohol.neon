// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_preview_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinPreviewRes _$JoinPreviewResFromJson(Map<String, dynamic> json) =>
    JoinPreviewRes(
      circle: JoinCircleRes.fromJson(json['circle'] as Map<String, dynamic>),
      inviter: UserRefRes.fromJson(json['inviter'] as Map<String, dynamic>),
      isMember: json['isMember'] as bool,
      slots: SlotsRes.fromJson(json['slots'] as Map<String, dynamic>),
      inviteId: json['inviteId'] as String?,
      code: json['code'] as String?,
      challenge: json['challenge'] == null
          ? null
          : JoinChallengeRes.fromJson(
              json['challenge'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$JoinPreviewResToJson(JoinPreviewRes instance) =>
    <String, dynamic>{
      'inviteId': instance.inviteId,
      'code': instance.code,
      'circle': instance.circle,
      'inviter': instance.inviter,
      'isMember': instance.isMember,
      'challenge': instance.challenge,
      'slots': instance.slots,
    };
