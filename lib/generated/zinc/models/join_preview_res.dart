// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'join_challenge_res.dart';
import 'join_circle_res.dart';
import 'slots_res.dart';
import 'user_ref_res.dart';

part 'join_preview_res.g.dart';

@JsonSerializable()
class JoinPreviewRes {
  const JoinPreviewRes({
    required this.circle,
    required this.inviter,
    required this.isMember,
    required this.slots,
    this.inviteId,
    this.code,
    this.challenge,
  });

  factory JoinPreviewRes.fromJson(Map<String, Object?> json) =>
      _$JoinPreviewResFromJson(json);

  final String? inviteId;
  final String? code;
  final JoinCircleRes circle;
  final UserRefRes inviter;
  final bool isMember;
  final JoinChallengeRes? challenge;
  final SlotsRes slots;

  Map<String, Object?> toJson() => _$JoinPreviewResToJson(this);
}
