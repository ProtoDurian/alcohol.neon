// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'link_apple_req.g.dart';

@JsonSerializable()
class LinkAppleReq {
  const LinkAppleReq({this.authorizationCode});

  factory LinkAppleReq.fromJson(Map<String, Object?> json) =>
      _$LinkAppleReqFromJson(json);

  final String? authorizationCode;

  Map<String, Object?> toJson() => _$LinkAppleReqToJson(this);
}
