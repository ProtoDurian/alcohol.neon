// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'member_res.g.dart';

@JsonSerializable()
class MemberRes {
  const MemberRes({
    required this.user,
    required this.isHost,
    required this.joinedAt,
  });

  factory MemberRes.fromJson(Map<String, Object?> json) =>
      _$MemberResFromJson(json);

  final UserRefRes user;
  final bool isHost;
  final DateTime joinedAt;

  Map<String, Object?> toJson() => _$MemberResToJson(this);
}
