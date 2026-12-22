// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'circle_member_res.g.dart';

@JsonSerializable()
class CircleMemberRes {
  const CircleMemberRes({
    required this.user,
    required this.joinedAt,
    this.role,
  });

  factory CircleMemberRes.fromJson(Map<String, Object?> json) =>
      _$CircleMemberResFromJson(json);

  final UserRefRes user;
  final String? role;
  final DateTime joinedAt;

  Map<String, Object?> toJson() => _$CircleMemberResToJson(this);
}
