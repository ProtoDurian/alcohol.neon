// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'member_day_res.dart';

part 'team_day_res.g.dart';

@JsonSerializable()
class TeamDayRes {
  const TeamDayRes({
    required this.done,
    required this.taking,
    this.date,
    this.members,
    this.message,
  });

  factory TeamDayRes.fromJson(Map<String, Object?> json) =>
      _$TeamDayResFromJson(json);

  final String? date;
  final int done;
  final int taking;
  final List<MemberDayRes>? members;
  final String? message;

  Map<String, Object?> toJson() => _$TeamDayResToJson(this);
}
