// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'quest_summary_res.dart';
import 'user_ref_res.dart';

part 'quest_ask_res.g.dart';

@JsonSerializable()
class QuestAskRes {
  const QuestAskRes({
    required this.id,
    required this.from,
    required this.quest,
    required this.memberCount,
    required this.expiresAt,
    this.code,
  });

  factory QuestAskRes.fromJson(Map<String, Object?> json) =>
      _$QuestAskResFromJson(json);

  final String id;
  final String? code;
  final UserRefRes from;
  final QuestSummaryRes quest;
  final int memberCount;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$QuestAskResToJson(this);
}
