// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'slots_res.g.dart';

@JsonSerializable()
class SlotsRes {
  const SlotsRes({
    required this.used,
    required this.limit,
    this.tier,
    this.nextOpensOn,
  });

  factory SlotsRes.fromJson(Map<String, Object?> json) =>
      _$SlotsResFromJson(json);

  final String? tier;
  final int used;
  final int limit;
  final String? nextOpensOn;

  Map<String, Object?> toJson() => _$SlotsResToJson(this);
}
