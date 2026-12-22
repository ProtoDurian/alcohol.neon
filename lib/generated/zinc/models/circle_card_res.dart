// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'circle_challenge_res.dart';
import 'user_ref_res.dart';

part 'circle_card_res.g.dart';

@JsonSerializable()
class CircleCardRes {
  const CircleCardRes({
    required this.id,
    required this.owner,
    required this.memberCount,
    required this.isOwner,
    this.name,
    this.challenges,
  });

  factory CircleCardRes.fromJson(Map<String, Object?> json) =>
      _$CircleCardResFromJson(json);

  final String id;
  final String? name;
  final UserRefRes owner;
  final int memberCount;
  final bool isOwner;
  final List<CircleChallengeRes>? challenges;

  Map<String, Object?> toJson() => _$CircleCardResToJson(this);
}
