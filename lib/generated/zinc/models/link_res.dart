// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'link_res.g.dart';

@JsonSerializable()
class LinkRes {
  const LinkRes({required this.expiresAt, this.code, this.url});

  factory LinkRes.fromJson(Map<String, Object?> json) =>
      _$LinkResFromJson(json);

  final String? code;
  final String? url;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => _$LinkResToJson(this);
}
