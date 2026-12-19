// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'subscription_event_res.g.dart';

@JsonSerializable()
class SubscriptionEventRes {
  const SubscriptionEventRes({
    required this.id,
    required this.occurredAt,
    this.type,
    this.fromTier,
    this.toTier,
    this.amount,
    this.currency,
    this.intentId,
    this.chargeKey,
  });

  factory SubscriptionEventRes.fromJson(Map<String, Object?> json) =>
      _$SubscriptionEventResFromJson(json);

  final String id;
  final String? type;
  final String? fromTier;
  final String? toTier;
  final String? amount;
  final String? currency;
  final String? intentId;
  final String? chargeKey;
  final DateTime occurredAt;

  Map<String, Object?> toJson() => _$SubscriptionEventResToJson(this);
}
