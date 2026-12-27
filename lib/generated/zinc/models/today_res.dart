// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'member_today_res.dart';

part 'today_res.g.dart';

@JsonSerializable()
class TodayRes {
  const TodayRes({
    required this.done,
    required this.taking,
    this.date,
    this.members,
  });

  factory TodayRes.fromJson(Map<String, Object?> json) =>
      _$TodayResFromJson(json);

  final String? date;
  final int done;
  final int taking;
  final List<MemberTodayRes>? members;

  Map<String, Object?> toJson() => _$TodayResToJson(this);
}
