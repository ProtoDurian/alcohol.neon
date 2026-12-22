// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'link_preview_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LinkPreviewRes _$LinkPreviewResFromJson(Map<String, dynamic> json) =>
    LinkPreviewRes(
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      circleName: json['circleName'] as String?,
    );

Map<String, dynamic> _$LinkPreviewResToJson(LinkPreviewRes instance) =>
    <String, dynamic>{
      'circleName': instance.circleName,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
