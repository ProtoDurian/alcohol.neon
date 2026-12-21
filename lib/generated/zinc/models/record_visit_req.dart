// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, unused_import, invalid_annotation_target, unnecessary_import

import 'package:json_annotation/json_annotation.dart';

part 'record_visit_req.g.dart';

@JsonSerializable()
class RecordVisitReq {
  const RecordVisitReq({this.date});

  factory RecordVisitReq.fromJson(Map<String, Object?> json) =>
      _$RecordVisitReqFromJson(json);

  final String? date;

  Map<String, Object?> toJson() => _$RecordVisitReqToJson(this);
}
