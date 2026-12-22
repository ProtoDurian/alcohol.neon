// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'checkout_req.g.dart';

@JsonSerializable()
class CheckoutReq {
  const CheckoutReq({this.tier, this.platform, this.storefront});

  factory CheckoutReq.fromJson(Map<String, Object?> json) =>
      _$CheckoutReqFromJson(json);

  final String? tier;
  final String? platform;
  final String? storefront;

  Map<String, Object?> toJson() => _$CheckoutReqToJson(this);
}
