// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'nudge_req.g.dart';

@JsonSerializable()
class NudgeReq {
  const NudgeReq({this.targetUserId});

  factory NudgeReq.fromJson(Map<String, Object?> json) =>
      _$NudgeReqFromJson(json);

  final String? targetUserId;

  Map<String, Object?> toJson() => _$NudgeReqToJson(this);
}
