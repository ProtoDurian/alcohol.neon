// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'keep_habits_res.g.dart';

@JsonSerializable()
class KeepHabitsRes {
  const KeepHabitsRes({this.habitIds});

  factory KeepHabitsRes.fromJson(Map<String, Object?> json) =>
      _$KeepHabitsResFromJson(json);

  final List<String>? habitIds;

  Map<String, Object?> toJson() => _$KeepHabitsResToJson(this);
}
