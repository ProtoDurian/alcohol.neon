// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_preview_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinPreviewRes _$JoinPreviewResFromJson(Map<String, dynamic> json) =>
    JoinPreviewRes(
      quest: QuestSummaryRes.fromJson(json['quest'] as Map<String, dynamic>),
      inviter: UserRefRes.fromJson(json['inviter'] as Map<String, dynamic>),
      memberCount: (json['memberCount'] as num).toInt(),
      full: json['full'] as bool,
      canUseStrava: json['canUseStrava'] as bool,
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      members: (json['members'] as List<dynamic>?)
          ?.map((e) => UserRefRes.fromJson(e as Map<String, dynamic>))
          .toList(),
      myStatus: json['myStatus'] as String?,
    );

Map<String, dynamic> _$JoinPreviewResToJson(JoinPreviewRes instance) =>
    <String, dynamic>{
      'quest': instance.quest,
      'inviter': instance.inviter,
      'members': instance.members,
      'memberCount': instance.memberCount,
      'myStatus': instance.myStatus,
      'full': instance.full,
      'canUseStrava': instance.canUseStrava,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
