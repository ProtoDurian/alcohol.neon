// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_cta_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SubscriptionCtaRes _$SubscriptionCtaResFromJson(Map<String, dynamic> json) =>
    SubscriptionCtaRes(
      variant: json['variant'] as String?,
      tier: json['tier'] as String?,
      source: json['source'] as String?,
      allowedActions: (json['allowedActions'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      checkedAt: json['checkedAt'] == null
          ? null
          : DateTime.parse(json['checkedAt'] as String),
    );

Map<String, dynamic> _$SubscriptionCtaResToJson(SubscriptionCtaRes instance) =>
    <String, dynamic>{
      'variant': instance.variant,
      'tier': instance.tier,
      'source': instance.source,
      'allowedActions': instance.allowedActions,
      'checkedAt': instance.checkedAt?.toIso8601String(),
    };
