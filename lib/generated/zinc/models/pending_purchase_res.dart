// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'pending_purchase_res.g.dart';

@JsonSerializable()
class PendingPurchaseRes {
  const PendingPurchaseRes({
    required this.attemptId,
    required this.until,
    required this.expired,
    this.tier,
    this.source,
  });

  factory PendingPurchaseRes.fromJson(Map<String, Object?> json) =>
      _$PendingPurchaseResFromJson(json);

  final String attemptId;
  final String? tier;
  final String? source;
  final DateTime until;
  final bool expired;

  Map<String, Object?> toJson() => _$PendingPurchaseResToJson(this);
}
