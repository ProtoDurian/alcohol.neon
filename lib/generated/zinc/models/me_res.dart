// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'me_res.g.dart';

@JsonSerializable()
class MeRes {
  const MeRes({
    required this.graceLeft,
    required this.muted,
    this.status,
    this.habitId,
    this.timezone,
    this.today,
    this.todayStatus,
    this.openCheckDate,
    this.slotOpensAt,
  });

  factory MeRes.fromJson(Map<String, Object?> json) => _$MeResFromJson(json);

  final String? status;
  final String? habitId;
  final String? timezone;
  final int graceLeft;
  final bool muted;
  final String? today;
  final String? todayStatus;
  final String? openCheckDate;
  final DateTime? slotOpensAt;

  Map<String, Object?> toJson() => _$MeResToJson(this);
}
