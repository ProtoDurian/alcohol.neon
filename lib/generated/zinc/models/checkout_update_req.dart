// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'checkout_update_req.g.dart';

@JsonSerializable()
class CheckoutUpdateReq {
  const CheckoutUpdateReq({this.result});

  factory CheckoutUpdateReq.fromJson(Map<String, Object?> json) =>
      _$CheckoutUpdateReqFromJson(json);

  final String? result;

  Map<String, Object?> toJson() => _$CheckoutUpdateReqToJson(this);
}
