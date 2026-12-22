// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'join_res.g.dart';

@JsonSerializable()
class JoinRes {
  const JoinRes({required this.circleId, this.challengeId, this.habitId});

  factory JoinRes.fromJson(Map<String, Object?> json) =>
      _$JoinResFromJson(json);

  final String circleId;
  final String? challengeId;
  final String? habitId;

  Map<String, Object?> toJson() => _$JoinResToJson(this);
}
