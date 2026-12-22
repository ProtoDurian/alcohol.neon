// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'challenge_habit_req.dart';

part 'join_challenge_req.g.dart';

@JsonSerializable()
class JoinChallengeReq {
  const JoinChallengeReq({required this.habit});

  factory JoinChallengeReq.fromJson(Map<String, Object?> json) =>
      _$JoinChallengeReqFromJson(json);

  final ChallengeHabitReq habit;

  Map<String, Object?> toJson() => _$JoinChallengeReqToJson(this);
}
