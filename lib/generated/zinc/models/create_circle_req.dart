// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'create_circle_req.g.dart';

@JsonSerializable()
class CreateCircleReq {
  const CreateCircleReq({this.name, this.inviteUserIds});

  factory CreateCircleReq.fromJson(Map<String, Object?> json) =>
      _$CreateCircleReqFromJson(json);

  final String? name;
  final List<String>? inviteUserIds;

  Map<String, Object?> toJson() => _$CreateCircleReqToJson(this);
}
