// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'visit_streak_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

VisitStreakRes _$VisitStreakResFromJson(Map<String, dynamic> json) =>
    VisitStreakRes(
      current: (json['current'] as num).toInt(),
      best: (json['best'] as num).toInt(),
      today: json['today'] as String?,
      lastVisit: json['lastVisit'] as String?,
      previousVisit: json['previousVisit'] as String?,
      last7Days: (json['last7Days'] as List<dynamic>?)
          ?.map((e) => VisitDayRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$VisitStreakResToJson(VisitStreakRes instance) =>
    <String, dynamic>{
      'current': instance.current,
      'best': instance.best,
      'today': instance.today,
      'lastVisit': instance.lastVisit,
      'previousVisit': instance.previousVisit,
      'last7Days': instance.last7Days,
    };
