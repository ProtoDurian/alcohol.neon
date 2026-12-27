// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MeRes _$MeResFromJson(Map<String, dynamic> json) => MeRes(
  isHost: json['isHost'] as bool,
  muted: json['muted'] as bool,
  practice: json['practice'] as bool,
  resting: json['resting'] as bool,
  canUseStrava: json['canUseStrava'] as bool,
  status: json['status'] as String?,
  habitId: json['habitId'] as String?,
  timezone: json['timezone'] as String?,
  shareDone: json['shareDone'] as bool?,
  ownGoal: (json['ownGoal'] as num?)?.toDouble(),
  startsOn: json['startsOn'] as String?,
  today: json['today'] as String?,
  todayStatus: json['todayStatus'] as String?,
);

Map<String, dynamic> _$MeResToJson(MeRes instance) => <String, dynamic>{
  'status': instance.status,
  'isHost': instance.isHost,
  'habitId': instance.habitId,
  'timezone': instance.timezone,
  'muted': instance.muted,
  'shareDone': instance.shareDone,
  'ownGoal': instance.ownGoal,
  'startsOn': instance.startsOn,
  'today': instance.today,
  'todayStatus': instance.todayStatus,
  'practice': instance.practice,
  'resting': instance.resting,
  'canUseStrava': instance.canUseStrava,
};
