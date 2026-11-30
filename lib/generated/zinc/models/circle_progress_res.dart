// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'circle_progress_res.g.dart';

@JsonSerializable()
class CircleProgressRes {
  const CircleProgressRes({
    required this.isSelf,
    required this.doneCount,
    required this.scheduledCount,
    this.userId,
    this.username,
    this.date,
  });

  factory CircleProgressRes.fromJson(Map<String, Object?> json) =>
      _$CircleProgressResFromJson(json);

  final String? userId;
  final String? username;
  final bool isSelf;
  final String? date;
  final int doneCount;
  final int scheduledCount;

  Map<String, Object?> toJson() => _$CircleProgressResToJson(this);
}
