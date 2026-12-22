// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'checkout_res.g.dart';

@JsonSerializable()
class CheckoutRes {
  const CheckoutRes({
    required this.attemptId,
    required this.priceCents,
    this.route,
    this.tier,
    this.storeProductId,
    this.storeBasePlanId,
    this.handoffUrl,
    this.expiresAt,
    this.currency,
  });

  factory CheckoutRes.fromJson(Map<String, Object?> json) =>
      _$CheckoutResFromJson(json);

  final String attemptId;
  final String? route;
  final String? tier;
  final String? storeProductId;
  final String? storeBasePlanId;
  final String? handoffUrl;
  final DateTime? expiresAt;
  final int priceCents;
  final String? currency;

  Map<String, Object?> toJson() => _$CheckoutResToJson(this);
}
