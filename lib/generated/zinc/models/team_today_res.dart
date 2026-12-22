// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'team_today_res.g.dart';

@JsonSerializable()
class TeamTodayRes {
  const TeamTodayRes({required this.done, required this.taking, this.date});

  factory TeamTodayRes.fromJson(Map<String, Object?> json) =>
      _$TeamTodayResFromJson(json);

  final String? date;
  final int done;
  final int taking;

  Map<String, Object?> toJson() => _$TeamTodayResToJson(this);
}
