// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'challenge_res.dart';

part 'challenge_list_res.g.dart';

@JsonSerializable()
class ChallengeListRes {
  const ChallengeListRes({this.quests});

  factory ChallengeListRes.fromJson(Map<String, Object?> json) =>
      _$ChallengeListResFromJson(json);

  final List<ChallengeRes>? quests;

  Map<String, Object?> toJson() => _$ChallengeListResToJson(this);
}
