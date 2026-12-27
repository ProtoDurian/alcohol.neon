// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'join_req.g.dart';

@JsonSerializable()
class JoinReq {
  const JoinReq({this.code, this.timezone, this.shareDone});

  factory JoinReq.fromJson(Map<String, Object?> json) =>
      _$JoinReqFromJson(json);

  final String? code;
  final String? timezone;
  final bool? shareDone;

  Map<String, Object?> toJson() => _$JoinReqToJson(this);
}
