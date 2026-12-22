// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'circle_card_res.dart';
import 'circle_invite_res.dart';

part 'circle_list_res.g.dart';

@JsonSerializable()
class CircleListRes {
  const CircleListRes({this.invites, this.circles});

  factory CircleListRes.fromJson(Map<String, Object?> json) =>
      _$CircleListResFromJson(json);

  final List<CircleInviteRes>? invites;
  final List<CircleCardRes>? circles;

  Map<String, Object?> toJson() => _$CircleListResToJson(this);
}
