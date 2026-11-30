// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'perfect_week_day_res.dart';

part 'perfect_week_res.g.dart';

@JsonSerializable()
class PerfectWeekRes {
  const PerfectWeekRes({
    required this.eligible,
    required this.earnsThisWeek,
    required this.balance,
    required this.cap,
    this.userId,
    this.weekStart,
    this.today,
    this.days,
    this.week,
    this.freezePolicy,
  });

  factory PerfectWeekRes.fromJson(Map<String, Object?> json) =>
      _$PerfectWeekResFromJson(json);

  final String? userId;
  final String? weekStart;
  final String? today;
  final List<PerfectWeekDayRes>? days;
  final String? week;
  final bool eligible;
  final bool earnsThisWeek;
  final int balance;
  final int cap;
  final String? freezePolicy;

  Map<String, Object?> toJson() => _$PerfectWeekResToJson(this);
}
