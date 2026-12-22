// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'user_ref_res.dart';

part 'history_member_res.g.dart';

@JsonSerializable()
class HistoryMemberRes {
  const HistoryMemberRes({required this.user, this.status});

  factory HistoryMemberRes.fromJson(Map<String, Object?> json) =>
      _$HistoryMemberResFromJson(json);

  final UserRefRes user;
  final String? status;

  Map<String, Object?> toJson() => _$HistoryMemberResToJson(this);
}
