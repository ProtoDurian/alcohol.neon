// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'circle_challenges_res.dart';
import 'circle_member_res.dart';
import 'pending_invite_res.dart';
import 'user_ref_res.dart';

part 'circle_res.g.dart';

@JsonSerializable()
class CircleRes {
  const CircleRes({
    required this.id,
    required this.owner,
    required this.isOwner,
    required this.challenges,
    this.name,
    this.members,
    this.pendingInvites,
  });

  factory CircleRes.fromJson(Map<String, Object?> json) =>
      _$CircleResFromJson(json);

  final String id;
  final String? name;
  final UserRefRes owner;
  final bool isOwner;
  final List<CircleMemberRes>? members;
  final List<PendingInviteRes>? pendingInvites;
  final CircleChallengesRes challenges;

  Map<String, Object?> toJson() => _$CircleResToJson(this);
}
