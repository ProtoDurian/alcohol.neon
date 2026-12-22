// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'checkout_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CheckoutRes _$CheckoutResFromJson(Map<String, dynamic> json) => CheckoutRes(
  attemptId: json['attemptId'] as String,
  priceCents: (json['priceCents'] as num).toInt(),
  route: json['route'] as String?,
  tier: json['tier'] as String?,
  storeProductId: json['storeProductId'] as String?,
  storeBasePlanId: json['storeBasePlanId'] as String?,
  handoffUrl: json['handoffUrl'] as String?,
  expiresAt: json['expiresAt'] == null
      ? null
      : DateTime.parse(json['expiresAt'] as String),
  currency: json['currency'] as String?,
);

Map<String, dynamic> _$CheckoutResToJson(CheckoutRes instance) =>
    <String, dynamic>{
      'attemptId': instance.attemptId,
      'route': instance.route,
      'tier': instance.tier,
      'storeProductId': instance.storeProductId,
      'storeBasePlanId': instance.storeBasePlanId,
      'handoffUrl': instance.handoffUrl,
      'expiresAt': instance.expiresAt?.toIso8601String(),
      'priceCents': instance.priceCents,
      'currency': instance.currency,
    };
