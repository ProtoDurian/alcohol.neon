// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'web_handoff_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

WebHandoffReq _$WebHandoffReqFromJson(Map<String, dynamic> json) =>
    WebHandoffReq(
      platform: json['platform'] as String?,
      storefront: json['storefront'] as String?,
      tier: json['tier'] as String?,
    );

Map<String, dynamic> _$WebHandoffReqToJson(WebHandoffReq instance) =>
    <String, dynamic>{
      'platform': instance.platform,
      'storefront': instance.storefront,
      'tier': instance.tier,
    };
