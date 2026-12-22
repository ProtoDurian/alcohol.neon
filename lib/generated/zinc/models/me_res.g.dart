// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MeRes _$MeResFromJson(Map<String, dynamic> json) => MeRes(
  graceLeft: (json['graceLeft'] as num).toInt(),
  muted: json['muted'] as bool,
  status: json['status'] as String?,
  habitId: json['habitId'] as String?,
  timezone: json['timezone'] as String?,
  today: json['today'] as String?,
  todayStatus: json['todayStatus'] as String?,
  openCheckDate: json['openCheckDate'] as String?,
  slotOpensAt: json['slotOpensAt'] == null
      ? null
      : DateTime.parse(json['slotOpensAt'] as String),
);

Map<String, dynamic> _$MeResToJson(MeRes instance) => <String, dynamic>{
  'status': instance.status,
  'habitId': instance.habitId,
  'timezone': instance.timezone,
  'graceLeft': instance.graceLeft,
  'muted': instance.muted,
  'today': instance.today,
  'todayStatus': instance.todayStatus,
  'openCheckDate': instance.openCheckDate,
  'slotOpensAt': instance.slotOpensAt?.toIso8601String(),
};
