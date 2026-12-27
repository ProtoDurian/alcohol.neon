// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'quest_summary_res.dart';
import 'user_ref_res.dart';

part 'join_preview_res.g.dart';

@JsonSerializable()
class JoinPreviewRes {
  const JoinPreviewRes({
    required this.quest,
    required this.inviter,
    required this.memberCount,
    required this.full,
    required this.canUseStrava,
    required this.expiresAt,
    this.members,
    this.myStatus,
  });

  factory JoinPreviewRes.fromJson(Map<String, Object?> json) =>
      _$JoinPreviewResFromJson(json);

  final QuestSummaryRes quest;
  final UserRefRes inviter;
  final List<UserRefRes>? members;
  final int memberCount;
  final String? myStatus;
  final bool full;
  final bool canUseStrava;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$JoinPreviewResToJson(this);
}
