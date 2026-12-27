// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'update_me_req.g.dart';

@JsonSerializable()
class UpdateMeReq {
  const UpdateMeReq({
    this.muted,
    this.ownGoal,
    this.clearOwnGoal,
    this.shareDone,
  });

  factory UpdateMeReq.fromJson(Map<String, Object?> json) =>
      _$UpdateMeReqFromJson(json);

  final bool? muted;
  final double? ownGoal;
  final bool? clearOwnGoal;
  final bool? shareDone;

  Map<String, Object?> toJson() => _$UpdateMeReqToJson(this);
}
