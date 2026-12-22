// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'challenge_summary_res.dart';

part 'circle_challenges_res.g.dart';

@JsonSerializable()
class CircleChallengesRes {
  const CircleChallengesRes({this.upcoming, this.active, this.past});

  factory CircleChallengesRes.fromJson(Map<String, Object?> json) =>
      _$CircleChallengesResFromJson(json);

  final List<ChallengeSummaryRes>? upcoming;
  final List<ChallengeSummaryRes>? active;
  final List<ChallengeSummaryRes>? past;

  Map<String, Object?> toJson() => _$CircleChallengesResToJson(this);
}
