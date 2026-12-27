// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'ask_friends_req.g.dart';

@JsonSerializable()
class AskFriendsReq {
  const AskFriendsReq({this.userIds});

  factory AskFriendsReq.fromJson(Map<String, Object?> json) =>
      _$AskFriendsReqFromJson(json);

  final List<String>? userIds;

  Map<String, Object?> toJson() => _$AskFriendsReqToJson(this);
}
