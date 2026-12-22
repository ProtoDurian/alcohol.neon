// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'invite_circle_req.g.dart';

@JsonSerializable()
class InviteCircleReq {
  const InviteCircleReq({this.userIds, this.challengeId});

  factory InviteCircleReq.fromJson(Map<String, Object?> json) =>
      _$InviteCircleReqFromJson(json);

  final List<String>? userIds;
  final String? challengeId;

  Map<String, Object?> toJson() => _$InviteCircleReqToJson(this);
}
