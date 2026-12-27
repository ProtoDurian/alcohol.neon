// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'visit_day_res.g.dart';

@JsonSerializable()
class VisitDayRes {
  const VisitDayRes({required this.ticked, this.date, this.vacation});

  factory VisitDayRes.fromJson(Map<String, Object?> json) =>
      _$VisitDayResFromJson(json);

  final String? date;
  final bool ticked;
  final bool? vacation;

  Map<String, Object?> toJson() => _$VisitDayResToJson(this);
}
