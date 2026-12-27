// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'create_challenge_req.g.dart';

@JsonSerializable()
class CreateChallengeReq {
  const CreateChallengeReq({
    required this.lengthDays,
    required this.allowNfc,
    required this.allowStrava,
    required this.autoLetIn,
    this.name,
    this.cover,
    this.habit,
    this.goalAmount,
    this.goalUnit,
    this.activity,
    this.daysOfWeek,
    this.timezone,
    this.shareDone,
    this.allowGrace,
  });

  factory CreateChallengeReq.fromJson(Map<String, Object?> json) =>
      _$CreateChallengeReqFromJson(json);

  final String? name;
  final String? cover;
  final String? habit;
  final double? goalAmount;
  final String? goalUnit;
  final String? activity;
  final List<String>? daysOfWeek;
  final int lengthDays;
  final bool allowNfc;
  final bool allowStrava;
  final bool autoLetIn;
  final String? timezone;
  final bool? shareDone;
  final bool? allowGrace;

  Map<String, Object?> toJson() => _$CreateChallengeReqToJson(this);
}
