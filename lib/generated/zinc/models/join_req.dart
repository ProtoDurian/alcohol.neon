// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'join_challenge_part_req.dart';

part 'join_req.g.dart';

@JsonSerializable()
class JoinReq {
  const JoinReq({
    required this.inviteId,
    required this.code,
    required this.challenge,
  });

  factory JoinReq.fromJson(Map<String, Object?> json) =>
      _$JoinReqFromJson(json);

  final String? inviteId;
  final String? code;
  final JoinChallengePartReq challenge;

  Map<String, Object?> toJson() => _$JoinReqToJson(this);
}
