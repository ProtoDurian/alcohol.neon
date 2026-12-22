// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'checkout_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CheckoutReq _$CheckoutReqFromJson(Map<String, dynamic> json) => CheckoutReq(
  tier: json['tier'] as String?,
  platform: json['platform'] as String?,
  storefront: json['storefront'] as String?,
);

Map<String, dynamic> _$CheckoutReqToJson(CheckoutReq instance) =>
    <String, dynamic>{
      'tier': instance.tier,
      'platform': instance.platform,
      'storefront': instance.storefront,
    };
