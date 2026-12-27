// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'visit_day_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VisitDayRes _$VisitDayResFromJson(Map<String, dynamic> json) => VisitDayRes(
  ticked: json['ticked'] as bool,
  date: json['date'] as String?,
  vacation: json['vacation'] as bool?,
);

Map<String, dynamic> _$VisitDayResToJson(VisitDayRes instance) =>
    <String, dynamic>{
      'date': instance.date,
      'ticked': instance.ticked,
      'vacation': instance.vacation,
    };
