// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'member_today_res.g.dart';

@JsonSerializable()
class MemberTodayRes {
  const MemberTodayRes({
    required this.user,
    required this.nudged,
    required this.canNudge,
    this.status,
  });

  factory MemberTodayRes.fromJson(Map<String, Object?> json) =>
      _$MemberTodayResFromJson(json);

  final UserRefRes user;
  final String? status;
  final bool nudged;
  final bool canNudge;

  Map<String, Object?> toJson() => _$MemberTodayResToJson(this);
}
