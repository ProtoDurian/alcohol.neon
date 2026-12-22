// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'mute_req.g.dart';

@JsonSerializable()
class MuteReq {
  const MuteReq({required this.muted});

  factory MuteReq.fromJson(Map<String, Object?> json) =>
      _$MuteReqFromJson(json);

  final bool muted;

  Map<String, Object?> toJson() => _$MuteReqToJson(this);
}
