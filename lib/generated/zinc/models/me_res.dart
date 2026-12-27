// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'me_res.g.dart';

@JsonSerializable()
class MeRes {
  const MeRes({
    required this.isHost,
    required this.muted,
    required this.practice,
    required this.resting,
    required this.canUseStrava,
    this.status,
    this.habitId,
    this.timezone,
    this.shareDone,
    this.ownGoal,
    this.startsOn,
    this.today,
    this.todayStatus,
  });

  factory MeRes.fromJson(Map<String, Object?> json) => _$MeResFromJson(json);

  final String? status;
  final bool isHost;
  final String? habitId;
  final String? timezone;
  final bool muted;
  final bool? shareDone;
  final double? ownGoal;
  final String? startsOn;
  final String? today;
  final String? todayStatus;
  final bool practice;
  final bool resting;
  final bool canUseStrava;

  Map<String, Object?> toJson() => _$MeResToJson(this);
}
