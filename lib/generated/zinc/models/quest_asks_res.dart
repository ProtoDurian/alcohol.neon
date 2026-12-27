// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'quest_ask_res.dart';

part 'quest_asks_res.g.dart';

@JsonSerializable()
class QuestAsksRes {
  const QuestAsksRes({this.asks});

  factory QuestAsksRes.fromJson(Map<String, Object?> json) =>
      _$QuestAsksResFromJson(json);

  final List<QuestAskRes>? asks;

  Map<String, Object?> toJson() => _$QuestAsksResToJson(this);
}
