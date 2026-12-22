// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscription_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SubscriptionRes _$SubscriptionResFromJson(Map<String, dynamic> json) =>
    SubscriptionRes(
      cancelAtPeriodEnd: json['cancelAtPeriodEnd'] as bool,
      userId: json['userId'] as String?,
      tier: json['tier'] as String?,
      status: json['status'] as String?,
      periodStart: json['periodStart'] as String?,
      periodEnd: json['periodEnd'] as String?,
      nextTier: json['nextTier'] as String?,
      source: json['source'] as String?,
      state: json['state'] as String?,
      hasAccess: json['hasAccess'] as bool?,
      autoRenew: json['autoRenew'] as bool?,
      planTier: json['planTier'] as String?,
      renewsAt: json['renewsAt'] as String?,
      accessEndsAt: json['accessEndsAt'] as String?,
      graceEndsAt: json['graceEndsAt'] as String?,
      pauseAt: json['pauseAt'] as String?,
      resumeAt: json['resumeAt'] as String?,
      endReason: json['endReason'] as String?,
      endedAt: json['endedAt'] as String?,
      pending: json['pending'] == null
          ? null
          : PendingPurchaseRes.fromJson(
              json['pending'] as Map<String, dynamic>,
            ),
      supportRequired: json['supportRequired'] as bool?,
      checkedAt: json['checkedAt'] == null
          ? null
          : DateTime.parse(json['checkedAt'] as String),
    );

Map<String, dynamic> _$SubscriptionResToJson(SubscriptionRes instance) =>
    <String, dynamic>{
      'userId': instance.userId,
      'tier': instance.tier,
      'status': instance.status,
      'periodStart': instance.periodStart,
      'periodEnd': instance.periodEnd,
      'cancelAtPeriodEnd': instance.cancelAtPeriodEnd,
      'nextTier': instance.nextTier,
      'source': instance.source,
      'state': instance.state,
      'hasAccess': instance.hasAccess,
      'autoRenew': instance.autoRenew,
      'planTier': instance.planTier,
      'renewsAt': instance.renewsAt,
      'accessEndsAt': instance.accessEndsAt,
      'graceEndsAt': instance.graceEndsAt,
      'pauseAt': instance.pauseAt,
      'resumeAt': instance.resumeAt,
      'endReason': instance.endReason,
      'endedAt': instance.endedAt,
      'pending': instance.pending,
      'supportRequired': instance.supportRequired,
      'checkedAt': instance.checkedAt?.toIso8601String(),
    };
