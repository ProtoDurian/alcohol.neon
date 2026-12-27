// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'ask_friends_res.g.dart';

@JsonSerializable()
class AskFriendsRes {
  const AskFriendsRes({required this.asked});

  factory AskFriendsRes.fromJson(Map<String, Object?> json) =>
      _$AskFriendsResFromJson(json);

  final int asked;

  Map<String, Object?> toJson() => _$AskFriendsResToJson(this);
}
