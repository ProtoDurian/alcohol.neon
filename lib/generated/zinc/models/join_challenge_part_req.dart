// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'challenge_habit_req.dart';

part 'join_challenge_part_req.g.dart';

@JsonSerializable()
class JoinChallengePartReq {
  const JoinChallengePartReq({required this.habit, this.challengeId});

  factory JoinChallengePartReq.fromJson(Map<String, Object?> json) =>
      _$JoinChallengePartReqFromJson(json);

  final String? challengeId;
  final ChallengeHabitReq habit;

  Map<String, Object?> toJson() => _$JoinChallengePartReqToJson(this);
}
