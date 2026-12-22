// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'update_circle_req.g.dart';

@JsonSerializable()
class UpdateCircleReq {
  const UpdateCircleReq({this.name});

  factory UpdateCircleReq.fromJson(Map<String, Object?> json) =>
      _$UpdateCircleReqFromJson(json);

  final String? name;

  Map<String, Object?> toJson() => _$UpdateCircleReqToJson(this);
}
