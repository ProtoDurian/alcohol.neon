// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'streak_res.g.dart';

@JsonSerializable()
class StreakRes {
  const StreakRes({
    required this.current,
    required this.best,
    this.confirmedThrough,
  });

  factory StreakRes.fromJson(Map<String, Object?> json) =>
      _$StreakResFromJson(json);

  final int current;
  final int best;
  final String? confirmedThrough;

  Map<String, Object?> toJson() => _$StreakResToJson(this);
}
