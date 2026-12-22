// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'circle_invite_res.g.dart';

@JsonSerializable()
class CircleInviteRes {
  const CircleInviteRes({
    required this.id,
    required this.circleId,
    required this.inviter,
    required this.invitee,
    required this.expiresAt,
    this.circleName,
    this.challengeId,
  });

  factory CircleInviteRes.fromJson(Map<String, Object?> json) =>
      _$CircleInviteResFromJson(json);

  final String id;
  final String circleId;
  final String? circleName;
  final UserRefRes inviter;
  final UserRefRes invitee;
  final String? challengeId;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$CircleInviteResToJson(this);
}
