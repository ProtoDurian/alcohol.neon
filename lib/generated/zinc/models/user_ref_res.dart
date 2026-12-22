// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'user_ref_res.g.dart';

@JsonSerializable()
class UserRefRes {
  const UserRefRes({this.userId, this.username});

  factory UserRefRes.fromJson(Map<String, Object?> json) =>
      _$UserRefResFromJson(json);

  final String? userId;
  final String? username;

  Map<String, Object?> toJson() => _$UserRefResToJson(this);
}
