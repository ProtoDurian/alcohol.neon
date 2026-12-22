// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'team_today_res.dart';

part 'circle_challenge_res.g.dart';

@JsonSerializable()
class CircleChallengeRes {
  const CircleChallengeRes({
    required this.id,
    this.task,
    this.status,
    this.today,
  });

  factory CircleChallengeRes.fromJson(Map<String, Object?> json) =>
      _$CircleChallengeResFromJson(json);

  final String id;
  final String? task;
  final String? status;
  final TeamTodayRes? today;

  Map<String, Object?> toJson() => _$CircleChallengeResToJson(this);
}
