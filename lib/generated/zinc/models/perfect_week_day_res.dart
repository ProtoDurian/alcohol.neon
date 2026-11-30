// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'perfect_week_day_res.g.dart';

@JsonSerializable()
class PerfectWeekDayRes {
  const PerfectWeekDayRes({this.date, this.dayOfWeek, this.state});

  factory PerfectWeekDayRes.fromJson(Map<String, Object?> json) =>
      _$PerfectWeekDayResFromJson(json);

  final String? date;
  final String? dayOfWeek;
  final String? state;

  Map<String, Object?> toJson() => _$PerfectWeekDayResToJson(this);
}
