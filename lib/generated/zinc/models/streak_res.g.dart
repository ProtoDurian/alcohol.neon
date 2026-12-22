// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'streak_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

StreakRes _$StreakResFromJson(Map<String, dynamic> json) => StreakRes(
  current: (json['current'] as num).toInt(),
  best: (json['best'] as num).toInt(),
  confirmedThrough: json['confirmedThrough'] as String?,
);

Map<String, dynamic> _$StreakResToJson(StreakRes instance) => <String, dynamic>{
  'current': instance.current,
  'best': instance.best,
  'confirmedThrough': instance.confirmedThrough,
};
