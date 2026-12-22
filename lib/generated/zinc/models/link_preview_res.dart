// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'link_preview_res.g.dart';

@JsonSerializable()
class LinkPreviewRes {
  const LinkPreviewRes({required this.expiresAt, this.circleName});

  factory LinkPreviewRes.fromJson(Map<String, Object?> json) =>
      _$LinkPreviewResFromJson(json);

  final String? circleName;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$LinkPreviewResToJson(this);
}
