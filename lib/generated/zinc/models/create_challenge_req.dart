// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'challenge_habit_req.dart';

part 'create_challenge_req.g.dart';

@JsonSerializable()
class CreateChallengeReq {
  const CreateChallengeReq({
    required this.circleId,
    required this.weeks,
    required this.openToLink,
    required this.habit,
    this.task,
    this.daysOfWeek,
    this.startDate,
    this.teamUserIds,
  });

  factory CreateChallengeReq.fromJson(Map<String, Object?> json) =>
      _$CreateChallengeReqFromJson(json);

  final String circleId;
  final String? task;
  final List<String>? daysOfWeek;
  final String? startDate;
  final int weeks;
  final List<String>? teamUserIds;
  final bool openToLink;
  final ChallengeHabitReq habit;

  Map<String, Object?> toJson() => _$CreateChallengeReqToJson(this);
}
