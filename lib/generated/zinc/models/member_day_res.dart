// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'member_day_res.g.dart';

@JsonSerializable()
class MemberDayRes {
  const MemberDayRes({
    required this.user,
    required this.nudged,
    required this.canNudge,
    this.status,
    this.nudgeDelivery,
  });

  factory MemberDayRes.fromJson(Map<String, Object?> json) =>
      _$MemberDayResFromJson(json);

  final UserRefRes user;
  final String? status;
  final bool nudged;
  final bool canNudge;
  final String? nudgeDelivery;

  Map<String, Object?> toJson() => _$MemberDayResToJson(this);
}
