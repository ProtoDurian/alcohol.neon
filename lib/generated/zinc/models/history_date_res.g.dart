// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'history_date_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

HistoryDateRes _$HistoryDateResFromJson(Map<String, dynamic> json) =>
    HistoryDateRes(
      date: json['date'] as String?,
      result: json['result'] as String?,
      streakAfter: (json['streakAfter'] as num?)?.toInt(),
    );

Map<String, dynamic> _$HistoryDateResToJson(HistoryDateRes instance) =>
    <String, dynamic>{
      'date': instance.date,
      'result': instance.result,
      'streakAfter': instance.streakAfter,
    };
