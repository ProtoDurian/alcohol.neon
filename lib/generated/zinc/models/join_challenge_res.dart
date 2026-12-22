// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'join_challenge_res.g.dart';

@JsonSerializable()
class JoinChallengeRes {
  const JoinChallengeRes({
    required this.id,
    required this.weeks,
    required this.checks,
    required this.joinDeadline,
    required this.isJoined,
    this.task,
    this.daysOfWeek,
    this.startDate,
    this.endDate,
    this.participants,
  });

  factory JoinChallengeRes.fromJson(Map<String, Object?> json) =>
      _$JoinChallengeResFromJson(json);

  final String id;
  final String? task;
  final List<String>? daysOfWeek;
  final String? startDate;
  final String? endDate;
  final int weeks;
  final int checks;
  final DateTime joinDeadline;
  final List<UserRefRes>? participants;
  final bool isJoined;

  Map<String, Object?> toJson() => _$JoinChallengeResToJson(this);
}
