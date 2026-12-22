// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'challenge_summary_res.g.dart';

@JsonSerializable()
class ChallengeSummaryRes {
  const ChallengeSummaryRes({
    required this.id,
    required this.joinedCount,
    required this.isParticipant,
    this.task,
    this.status,
    this.startDate,
    this.endDate,
    this.together,
    this.scheduledDays,
  });

  factory ChallengeSummaryRes.fromJson(Map<String, Object?> json) =>
      _$ChallengeSummaryResFromJson(json);

  final String id;
  final String? task;
  final String? status;
  final String? startDate;
  final String? endDate;
  final int joinedCount;
  final bool isParticipant;
  final int? together;
  final int? scheduledDays;

  Map<String, Object?> toJson() => _$ChallengeSummaryResToJson(this);
}
