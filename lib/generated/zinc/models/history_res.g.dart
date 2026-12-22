// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'history_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

HistoryRes _$HistoryResFromJson(Map<String, dynamic> json) => HistoryRes(
  dates: (json['dates'] as List<dynamic>?)
      ?.map((e) => HistoryDateRes.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$HistoryResToJson(HistoryRes instance) =>
    <String, dynamic>{'dates': instance.dates};
