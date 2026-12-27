// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'grace_res.g.dart';

@JsonSerializable()
class GraceRes {
  const GraceRes({required this.left, required this.total});

  factory GraceRes.fromJson(Map<String, Object?> json) =>
      _$GraceResFromJson(json);

  final int left;
  final int total;

  Map<String, Object?> toJson() => _$GraceResToJson(this);
}
