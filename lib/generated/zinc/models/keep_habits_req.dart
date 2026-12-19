// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'keep_habits_req.g.dart';

@JsonSerializable()
class KeepHabitsReq {
  const KeepHabitsReq({this.habitIds});

  factory KeepHabitsReq.fromJson(Map<String, Object?> json) =>
      _$KeepHabitsReqFromJson(json);

  final List<String>? habitIds;

  Map<String, Object?> toJson() => _$KeepHabitsReqToJson(this);
}
