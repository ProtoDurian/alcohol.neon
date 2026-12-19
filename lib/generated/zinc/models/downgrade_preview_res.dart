// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'downgrade_habit_res.dart';

part 'downgrade_preview_res.g.dart';

@JsonSerializable()
class DowngradePreviewRes {
  const DowngradePreviewRes({this.tier, this.habitsMax, this.habits});

  factory DowngradePreviewRes.fromJson(Map<String, Object?> json) =>
      _$DowngradePreviewResFromJson(json);

  final String? tier;
  final int? habitsMax;
  final List<DowngradeHabitRes>? habits;

  Map<String, Object?> toJson() => _$DowngradePreviewResToJson(this);
}
