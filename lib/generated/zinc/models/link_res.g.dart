// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'link_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

LinkRes _$LinkResFromJson(Map<String, dynamic> json) => LinkRes(
  expiresAt: DateTime.parse(json['expiresAt'] as String),
  code: json['code'] as String?,
  url: json['url'] as String?,
);

Map<String, dynamic> _$LinkResToJson(LinkRes instance) => <String, dynamic>{
  'code': instance.code,
  'url': instance.url,
  'expiresAt': instance.expiresAt.toIso8601String(),
};
