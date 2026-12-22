// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'pending_purchase_res.dart';

part 'subscription_res.g.dart';

@JsonSerializable()
class SubscriptionRes {
  const SubscriptionRes({
    required this.cancelAtPeriodEnd,
    this.userId,
    this.tier,
    this.status,
    this.periodStart,
    this.periodEnd,
    this.nextTier,
    this.source,
    this.state,
    this.hasAccess,
    this.autoRenew,
    this.planTier,
    this.renewsAt,
    this.accessEndsAt,
    this.graceEndsAt,
    this.pauseAt,
    this.resumeAt,
    this.endReason,
    this.endedAt,
    this.pending,
    this.supportRequired,
    this.checkedAt,
  });

  factory SubscriptionRes.fromJson(Map<String, Object?> json) =>
      _$SubscriptionResFromJson(json);

  final String? userId;
  final String? tier;
  final String? status;
  final String? periodStart;
  final String? periodEnd;
  final bool cancelAtPeriodEnd;
  final String? nextTier;
  final String? source;
  final String? state;
  final bool? hasAccess;
  final bool? autoRenew;
  final String? planTier;
  final String? renewsAt;
  final String? accessEndsAt;
  final String? graceEndsAt;
  final String? pauseAt;
  final String? resumeAt;
  final String? endReason;
  final String? endedAt;
  final PendingPurchaseRes? pending;
  final bool? supportRequired;
  final DateTime? checkedAt;

  Map<String, Object?> toJson() => _$SubscriptionResToJson(this);
}
