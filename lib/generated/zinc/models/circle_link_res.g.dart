// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_link_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleLinkRes _$CircleLinkResFromJson(Map<String, dynamic> json) =>
    CircleLinkRes(
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      code: json['code'] as String?,
      url: json['url'] as String?,
      challengeId: json['challengeId'] as String?,
    );

Map<String, dynamic> _$CircleLinkResToJson(CircleLinkRes instance) =>
    <String, dynamic>{
      'code': instance.code,
      'url': instance.url,
      'challengeId': instance.challengeId,
      'expiresAt': instance.expiresAt.toIso8601String(),
    };
