// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'pending_invite_res.g.dart';

@JsonSerializable()
class PendingInviteRes {
  const PendingInviteRes({
    required this.id,
    required this.invitee,
    required this.expiresAt,
    this.challengeId,
  });

  factory PendingInviteRes.fromJson(Map<String, Object?> json) =>
      _$PendingInviteResFromJson(json);

  final String id;
  final UserRefRes invitee;
  final String? challengeId;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$PendingInviteResToJson(this);
}
