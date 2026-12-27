// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'grace_res.dart';
import 'me_res.dart';
import 'member_res.dart';
import 'streak_res.dart';
import 'today_res.dart';
import 'user_ref_res.dart';

part 'challenge_res.g.dart';

@JsonSerializable()
class ChallengeRes {
  const ChallengeRes({
    required this.id,
    required this.lengthDays,
    required this.allowNfc,
    required this.allowStrava,
    required this.autoLetIn,
    required this.host,
    required this.streak,
    required this.grace,
    required this.me,
    required this.allowGrace,
    this.name,
    this.cover,
    this.habit,
    this.goalAmount,
    this.goalUnit,
    this.activity,
    this.task,
    this.daysOfWeek,
    this.status,
    this.startDate,
    this.endDate,
    this.dayNumber,
    this.previousId,
    this.nextId,
    this.today,
    this.members,
    this.requests,
  });

  factory ChallengeRes.fromJson(Map<String, Object?> json) =>
      _$ChallengeResFromJson(json);

  final String id;
  final String? name;
  final String? cover;
  final String? habit;
  final double? goalAmount;
  final String? goalUnit;
  final String? activity;
  final String? task;
  final List<String>? daysOfWeek;
  final int lengthDays;
  final bool allowNfc;
  final bool allowStrava;
  final bool autoLetIn;
  final String? status;
  final String? startDate;
  final String? endDate;
  final int? dayNumber;
  final UserRefRes host;
  final String? previousId;
  final String? nextId;
  final StreakRes streak;
  final GraceRes grace;
  final MeRes me;
  final TodayRes? today;
  final List<MemberRes>? members;
  final List<UserRefRes>? requests;
  final bool allowGrace;

  Map<String, Object?> toJson() => _$ChallengeResToJson(this);
}
