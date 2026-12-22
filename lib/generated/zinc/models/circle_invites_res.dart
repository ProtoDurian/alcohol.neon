// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'pending_invite_res.dart';

part 'circle_invites_res.g.dart';

@JsonSerializable()
class CircleInvitesRes {
  const CircleInvitesRes({this.invites});

  factory CircleInvitesRes.fromJson(Map<String, Object?> json) =>
      _$CircleInvitesResFromJson(json);

  final List<PendingInviteRes>? invites;

  Map<String, Object?> toJson() => _$CircleInvitesResToJson(this);
}
