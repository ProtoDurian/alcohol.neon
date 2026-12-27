// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'link_preview_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LinkPreviewRes _$LinkPreviewResFromJson(Map<String, dynamic> json) =>
    LinkPreviewRes(
      lengthDays: (json['lengthDays'] as num).toInt(),
      memberCount: (json['memberCount'] as num).toInt(),
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      inviterUsername: json['inviterUsername'] as String?,
      name: json['name'] as String?,
      cover: json['cover'] as String?,
      task: json['task'] as String?,
      habit: json['habit'] as String?,
      goalAmount: (json['goalAmount'] as num?)?.toDouble(),
      goalUnit: json['goalUnit'] as String?,
      daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$LinkPreviewResToJson(LinkPreviewRes instance) =>
    <String, dynamic>{
      'inviterUsername': instance.inviterUsername,
      'name': instance.name,
      'cover': instance.cover,
      'task': instance.task,
      'habit': instance.habit,
      'goalAmount': instance.goalAmount,
      'goalUnit': instance.goalUnit,
      'daysOfWeek': instance.daysOfWeek,
      'lengthDays': instance.lengthDays,
      'memberCount': instance.memberCount,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
