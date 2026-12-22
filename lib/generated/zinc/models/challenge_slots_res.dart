// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'personal_slots_res.dart';

part 'challenge_slots_res.g.dart';

@JsonSerializable()
class ChallengeSlotsRes {
  const ChallengeSlotsRes({
    required this.used,
    required this.limit,
    required this.personal,
    this.tier,
    this.nextOpensOn,
  });

  factory ChallengeSlotsRes.fromJson(Map<String, Object?> json) =>
      _$ChallengeSlotsResFromJson(json);

  final String? tier;
  final int used;
  final int limit;
  final String? nextOpensOn;
  final PersonalSlotsRes personal;

  Map<String, Object?> toJson() => _$ChallengeSlotsResToJson(this);
}
