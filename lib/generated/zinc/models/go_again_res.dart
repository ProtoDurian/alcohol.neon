// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'go_again_res.g.dart';

@JsonSerializable()
class GoAgainRes {
  const GoAgainRes({required this.challengeId});

  factory GoAgainRes.fromJson(Map<String, Object?> json) =>
      _$GoAgainResFromJson(json);

  final String challengeId;

  Map<String, Object?> toJson() => _$GoAgainResToJson(this);
}
