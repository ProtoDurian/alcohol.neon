// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'link_preview_res.g.dart';

@JsonSerializable()
class LinkPreviewRes {
  const LinkPreviewRes({
    required this.lengthDays,
    required this.memberCount,
    required this.expiresAt,
    this.inviterUsername,
    this.name,
    this.cover,
    this.task,
    this.habit,
    this.goalAmount,
    this.goalUnit,
    this.daysOfWeek,
  });

  factory LinkPreviewRes.fromJson(Map<String, Object?> json) =>
      _$LinkPreviewResFromJson(json);

  final String? inviterUsername;
  final String? name;
  final String? cover;
  final String? task;
  final String? habit;
  final double? goalAmount;
  final String? goalUnit;
  final List<String>? daysOfWeek;
  final int lengthDays;
  final int memberCount;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$LinkPreviewResToJson(this);
}
