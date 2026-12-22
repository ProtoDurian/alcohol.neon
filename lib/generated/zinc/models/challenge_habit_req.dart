// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'challenge_habit_req.g.dart';

@JsonSerializable()
class ChallengeHabitReq {
  const ChallengeHabitReq({
    this.timezone,
    this.habitTime,
    this.notificationTime,
    this.stake,
    this.charityId,
  });

  factory ChallengeHabitReq.fromJson(Map<String, Object?> json) =>
      _$ChallengeHabitReqFromJson(json);

  final String? timezone;
  final String? habitTime;
  final String? notificationTime;
  final String? stake;
  final String? charityId;

  Map<String, Object?> toJson() => _$ChallengeHabitReqToJson(this);
}
