// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'me_res.dart';
import 'participant_res.dart';
import 'streak_res.dart';
import 'team_day_res.dart';
import 'user_ref_res.dart';
import 'waiting_date_res.dart';

part 'challenge_res.g.dart';

@JsonSerializable()
class ChallengeRes {
  const ChallengeRes({
    required this.id,
    required this.circleId,
    required this.host,
    required this.weeks,
    required this.checks,
    required this.joinDeadline,
    required this.openToLink,
    required this.streak,
    required this.me,
    this.circleName,
    this.task,
    this.daysOfWeek,
    this.startDate,
    this.endDate,
    this.status,
    this.day,
    this.waitingDates,
    this.participants,
  });

  factory ChallengeRes.fromJson(Map<String, Object?> json) =>
      _$ChallengeResFromJson(json);

  final String id;
  final String circleId;
  final String? circleName;
  final UserRefRes host;
  final String? task;
  final List<String>? daysOfWeek;
  final String? startDate;
  final String? endDate;
  final int weeks;
  final int checks;
  final DateTime joinDeadline;
  final bool openToLink;
  final String? status;
  final StreakRes streak;
  final MeRes me;
  final TeamDayRes? day;
  final List<WaitingDateRes>? waitingDates;
  final List<ParticipantRes>? participants;

  Map<String, Object?> toJson() => _$ChallengeResToJson(this);
}
