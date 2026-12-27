// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'quest_summary_res.g.dart';

@JsonSerializable()
class QuestSummaryRes {
  const QuestSummaryRes({
    required this.id,
    required this.lengthDays,
    required this.allowNfc,
    required this.allowStrava,
    required this.autoLetIn,
    required this.allowGrace,
    this.name,
    this.cover,
    this.task,
    this.habit,
    this.goalAmount,
    this.goalUnit,
    this.activity,
    this.daysOfWeek,
    this.status,
    this.startDate,
  });

  factory QuestSummaryRes.fromJson(Map<String, Object?> json) =>
      _$QuestSummaryResFromJson(json);

  final String id;
  final String? name;
  final String? cover;
  final String? task;
  final String? habit;
  final double? goalAmount;
  final String? goalUnit;
  final String? activity;
  final List<String>? daysOfWeek;
  final int lengthDays;
  final String? status;
  final String? startDate;
  final bool allowNfc;
  final bool allowStrava;
  final bool autoLetIn;
  final bool allowGrace;

  Map<String, Object?> toJson() => _$QuestSummaryResToJson(this);
}
