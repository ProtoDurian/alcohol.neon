// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'waiting_date_res.g.dart';

@JsonSerializable()
class WaitingDateRes {
  const WaitingDateRes({required this.waitingFor, this.date});

  factory WaitingDateRes.fromJson(Map<String, Object?> json) =>
      _$WaitingDateResFromJson(json);

  final String? date;
  final int waitingFor;

  Map<String, Object?> toJson() => _$WaitingDateResToJson(this);
}
