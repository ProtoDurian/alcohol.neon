// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'circle_link_res.g.dart';

@JsonSerializable()
class CircleLinkRes {
  const CircleLinkRes({
    required this.expiresAt,
    this.code,
    this.url,
    this.challengeId,
  });

  factory CircleLinkRes.fromJson(Map<String, Object?> json) =>
      _$CircleLinkResFromJson(json);

  final String? code;
  final String? url;
  final String? challengeId;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$CircleLinkResToJson(this);
}
