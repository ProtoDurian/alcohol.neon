// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'join_circle_res.g.dart';

@JsonSerializable()
class JoinCircleRes {
  const JoinCircleRes({
    required this.id,
    required this.owner,
    required this.memberCount,
    this.name,
    this.members,
  });

  factory JoinCircleRes.fromJson(Map<String, Object?> json) =>
      _$JoinCircleResFromJson(json);

  final String id;
  final String? name;
  final UserRefRes owner;
  final List<UserRefRes>? members;
  final int memberCount;

  Map<String, Object?> toJson() => _$JoinCircleResToJson(this);
}
