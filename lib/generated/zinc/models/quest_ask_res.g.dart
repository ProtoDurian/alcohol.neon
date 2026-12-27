// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quest_ask_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

QuestAskRes _$QuestAskResFromJson(Map<String, dynamic> json) => QuestAskRes(
  id: json['id'] as String,
  from: UserRefRes.fromJson(json['from'] as Map<String, dynamic>),
  quest: QuestSummaryRes.fromJson(json['quest'] as Map<String, dynamic>),
  memberCount: (json['memberCount'] as num).toInt(),
  expiresAt: DateTime.parse(json['expiresAt'] as String),
  code: json['code'] as String?,
);

Map<String, dynamic> _$QuestAskResToJson(QuestAskRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'code': instance.code,
      'from': instance.from,
      'quest': instance.quest,
      'memberCount': instance.memberCount,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
