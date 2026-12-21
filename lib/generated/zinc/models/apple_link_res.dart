// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'apple_link_res.g.dart';

@JsonSerializable()
class AppleLinkRes {
  const AppleLinkRes({required this.hasToken});

  factory AppleLinkRes.fromJson(Map<String, Object?> json) =>
      _$AppleLinkResFromJson(json);

  final bool hasToken;

  Map<String, Object?> toJson() => _$AppleLinkResToJson(this);
}
