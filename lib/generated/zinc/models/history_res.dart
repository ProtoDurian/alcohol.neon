// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

import 'history_date_res.dart';

part 'history_res.g.dart';

@JsonSerializable()
class HistoryRes {
  const HistoryRes({this.dates});

  factory HistoryRes.fromJson(Map<String, Object?> json) =>
      _$HistoryResFromJson(json);

  final List<HistoryDateRes>? dates;

  Map<String, Object?> toJson() => _$HistoryResToJson(this);
}
