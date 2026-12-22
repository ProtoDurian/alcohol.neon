// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pending_purchase_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PendingPurchaseRes _$PendingPurchaseResFromJson(Map<String, dynamic> json) =>
    PendingPurchaseRes(
      attemptId: json['attemptId'] as String,
      until: DateTime.parse(json['until'] as String),
      expired: json['expired'] as bool,
      tier: json['tier'] as String?,
      source: json['source'] as String?,
    );

Map<String, dynamic> _$PendingPurchaseResToJson(PendingPurchaseRes instance) =>
    <String, dynamic>{
      'attemptId': instance.attemptId,
      'tier': instance.tier,
      'source': instance.source,
      'until': instance.until.toIso8601String(),
      'expired': instance.expired,
    };
