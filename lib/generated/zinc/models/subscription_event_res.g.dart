// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_event_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SubscriptionEventRes _$SubscriptionEventResFromJson(
  Map<String, dynamic> json,
) => SubscriptionEventRes(
  id: json['id'] as String,
  occurredAt: DateTime.parse(json['occurredAt'] as String),
  type: json['type'] as String?,
  fromTier: json['fromTier'] as String?,
  toTier: json['toTier'] as String?,
  amount: json['amount'] as String?,
  currency: json['currency'] as String?,
  intentId: json['intentId'] as String?,
  chargeKey: json['chargeKey'] as String?,
);

Map<String, dynamic> _$SubscriptionEventResToJson(
  SubscriptionEventRes instance,
) => <String, dynamic>{
  'id': instance.id,
  'type': instance.type,
  'fromTier': instance.fromTier,
  'toTier': instance.toTier,
  'amount': instance.amount,
  'currency': instance.currency,
  'intentId': instance.intentId,
  'chargeKey': instance.chargeKey,
  'occurredAt': instance.occurredAt.toIso8601String(),
};
