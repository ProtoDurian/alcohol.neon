// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'habit_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

HabitRes _$HabitResFromJson(Map<String, dynamic> json) => HabitRes(
  id: json['id'] as String,
  version: (json['version'] as num).toInt(),
  enabled: json['enabled'] as bool,
  sortOrder: (json['sortOrder'] as num).toInt(),
  paused: json['paused'] as bool,
  userId: json['userId'] as String?,
  routineId: json['routineId'] as String?,
  pictureKey: json['pictureKey'] as String?,
  challengeId: json['challengeId'] as String?,
  startsOn: json['startsOn'] as String?,
  endsOn: json['endsOn'] as String?,
);

Map<String, dynamic> _$HabitResToJson(HabitRes instance) => <String, dynamic>{
  'id': instance.id,
  'version': instance.version,
  'userId': instance.userId,
  'enabled': instance.enabled,
  'routineId': instance.routineId,
  'sortOrder': instance.sortOrder,
  'paused': instance.paused,
  'pictureKey': instance.pictureKey,
  'challengeId': instance.challengeId,
  'startsOn': instance.startsOn,
  'endsOn': instance.endsOn,
};
