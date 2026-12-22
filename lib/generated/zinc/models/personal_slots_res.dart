// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'personal_slots_res.g.dart';

@JsonSerializable()
class PersonalSlotsRes {
  const PersonalSlotsRes({required this.used, this.limit});

  factory PersonalSlotsRes.fromJson(Map<String, Object?> json) =>
      _$PersonalSlotsResFromJson(json);

  final int used;
  final int? limit;

  Map<String, Object?> toJson() => _$PersonalSlotsResToJson(this);
}
