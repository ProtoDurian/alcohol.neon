// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'visit_day_res.dart';

part 'visit_streak_res.g.dart';

@JsonSerializable()
class VisitStreakRes {
  const VisitStreakRes({
    required this.current,
    required this.best,
    this.today,
    this.lastVisit,
    this.previousVisit,
    this.last7Days,
  });

  factory VisitStreakRes.fromJson(Map<String, Object?> json) =>
      _$VisitStreakResFromJson(json);

  final int current;
  final int best;
  final String? today;
  final String? lastVisit;
  final String? previousVisit;
  final List<VisitDayRes>? last7Days;

  Map<String, Object?> toJson() => _$VisitStreakResToJson(this);
}
