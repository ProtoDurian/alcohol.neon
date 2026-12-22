// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'history_member_res.dart';

part 'history_date_res.g.dart';

@JsonSerializable()
class HistoryDateRes {
  const HistoryDateRes({
    this.date,
    this.result,
    this.streakAfter,
    this.myGraceUsed,
    this.members,
  });

  factory HistoryDateRes.fromJson(Map<String, Object?> json) =>
      _$HistoryDateResFromJson(json);

  final String? date;
  final String? result;
  final int? streakAfter;
  final bool? myGraceUsed;
  final List<HistoryMemberRes>? members;

  Map<String, Object?> toJson() => _$HistoryDateResToJson(this);
}
