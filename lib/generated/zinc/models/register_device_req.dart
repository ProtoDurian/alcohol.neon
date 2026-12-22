// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'register_device_req.g.dart';

@JsonSerializable()
class RegisterDeviceReq {
  const RegisterDeviceReq({this.token, this.platform});

  factory RegisterDeviceReq.fromJson(Map<String, Object?> json) =>
      _$RegisterDeviceReqFromJson(json);

  final String? token;
  final String? platform;

  Map<String, Object?> toJson() => _$RegisterDeviceReqToJson(this);
}
