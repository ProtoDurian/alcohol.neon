// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'habit_charity_ref_res.dart';
import 'habit_status_res.dart';
import 'habit_version_meta_res.dart';
import 'stake_res.dart';

part 'habit_overview_habit_res.g.dart';

@JsonSerializable()
class HabitOverviewHabitRes {
  const HabitOverviewHabitRes({
    required this.stake,
    required this.enabled,
    required this.status,
    required this.timeLeftToEodMinutes,
    required this.version,
    this.id,
    this.name,
    this.notificationTime,
    this.timezone,
    this.days,
    this.charity,
    this.totalDebt,
    this.deadlineTime,
    this.todayDeadlineUtc,
    this.proof,
    this.routineId,
    this.sortOrder,
    this.habitTime,
    this.canUndo,
    this.suspendedProof,
    this.paused,
    this.firstDay,
    this.pictureKey,
    this.challengeId,
    this.startsOn,
    this.endsOn,
  });

  factory HabitOverviewHabitRes.fromJson(Map<String, Object?> json) =>
      _$HabitOverviewHabitResFromJson(json);

  final String? id;
  final String? name;
  final String? notificationTime;
  final String? timezone;
  final List<bool>? days;
  final StakeRes stake;
  final bool enabled;
  final HabitCharityRefRes? charity;
  final HabitStatusRes status;
  final int timeLeftToEodMinutes;
  final HabitVersionMetaRes version;
  final String? totalDebt;
  final String? deadlineTime;
  final DateTime? todayDeadlineUtc;
  final String? proof;
  final String? routineId;
  final int? sortOrder;
  final String? habitTime;
  final bool? canUndo;
  final String? suspendedProof;
  final bool? paused;
  final String? firstDay;
  final String? pictureKey;
  final String? challengeId;
  final String? startsOn;
  final String? endsOn;

  Map<String, Object?> toJson() => _$HabitOverviewHabitResToJson(this);
}
