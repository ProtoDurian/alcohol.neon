// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'waiting_date_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

WaitingDateRes _$WaitingDateResFromJson(Map<String, dynamic> json) =>
    WaitingDateRes(
      waitingFor: (json['waitingFor'] as num).toInt(),
      date: json['date'] as String?,
    );

Map<String, dynamic> _$WaitingDateResToJson(WaitingDateRes instance) =>
    <String, dynamic>{'date': instance.date, 'waitingFor': instance.waitingFor};
