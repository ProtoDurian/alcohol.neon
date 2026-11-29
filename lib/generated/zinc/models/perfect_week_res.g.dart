// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'perfect_week_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PerfectWeekRes _$PerfectWeekResFromJson(Map<String, dynamic> json) =>
    PerfectWeekRes(
      eligible: json['eligible'] as bool,
      earnsThisWeek: json['earnsThisWeek'] as bool,
      balance: (json['balance'] as num).toInt(),
      cap: (json['cap'] as num).toInt(),
      userId: json['userId'] as String?,
      weekStart: json['weekStart'] as String?,
      today: json['today'] as String?,
      days: (json['days'] as List<dynamic>?)
          ?.map((e) => PerfectWeekDayRes.fromJson(e as Map<String, dynamic>))
          .toList(),
      week: json['week'] as String?,
      freezePolicy: json['freezePolicy'] as String?,
    );

Map<String, dynamic> _$PerfectWeekResToJson(PerfectWeekRes instance) =>
    <String, dynamic>{
      'userId': instance.userId,
      'weekStart': instance.weekStart,
      'today': instance.today,
      'days': instance.days,
      'week': instance.week,
      'eligible': instance.eligible,
      'earnsThisWeek': instance.earnsThisWeek,
      'balance': instance.balance,
      'cap': instance.cap,
      'freezePolicy': instance.freezePolicy,
    };
