// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'habit_overview_habit_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

HabitOverviewHabitRes _$HabitOverviewHabitResFromJson(
  Map<String, dynamic> json,
) => HabitOverviewHabitRes(
  stake: StakeRes.fromJson(json['stake'] as Map<String, dynamic>),
  enabled: json['enabled'] as bool,
  status: HabitStatusRes.fromJson(json['status'] as Map<String, dynamic>),
  timeLeftToEodMinutes: (json['timeLeftToEodMinutes'] as num).toInt(),
  version: HabitVersionMetaRes.fromJson(
    json['version'] as Map<String, dynamic>,
  ),
  id: json['id'] as String?,
  name: json['name'] as String?,
  notificationTime: json['notificationTime'] as String?,
  timezone: json['timezone'] as String?,
  days: (json['days'] as List<dynamic>?)?.map((e) => e as bool).toList(),
  charity: json['charity'] == null
      ? null
      : HabitCharityRefRes.fromJson(json['charity'] as Map<String, dynamic>),
  totalDebt: json['totalDebt'] as String?,
  deadlineTime: json['deadlineTime'] as String?,
  todayDeadlineUtc: json['todayDeadlineUtc'] == null
      ? null
      : DateTime.parse(json['todayDeadlineUtc'] as String),
  proof: json['proof'] as String?,
  routineId: json['routineId'] as String?,
  sortOrder: (json['sortOrder'] as num?)?.toInt(),
  habitTime: json['habitTime'] as String?,
  canUndo: json['canUndo'] as bool?,
  suspendedProof: json['suspendedProof'] as String?,
  paused: json['paused'] as bool?,
  firstDay: json['firstDay'] as String?,
  pictureKey: json['pictureKey'] as String?,
  challengeId: json['challengeId'] as String?,
  startsOn: json['startsOn'] as String?,
  endsOn: json['endsOn'] as String?,
);

Map<String, dynamic> _$HabitOverviewHabitResToJson(
  HabitOverviewHabitRes instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'notificationTime': instance.notificationTime,
  'timezone': instance.timezone,
  'days': instance.days,
  'stake': instance.stake,
  'enabled': instance.enabled,
  'charity': instance.charity,
  'status': instance.status,
  'timeLeftToEodMinutes': instance.timeLeftToEodMinutes,
  'version': instance.version,
  'totalDebt': instance.totalDebt,
  'deadlineTime': instance.deadlineTime,
  'todayDeadlineUtc': instance.todayDeadlineUtc?.toIso8601String(),
  'proof': instance.proof,
  'routineId': instance.routineId,
  'sortOrder': instance.sortOrder,
  'habitTime': instance.habitTime,
  'canUndo': instance.canUndo,
  'suspendedProof': instance.suspendedProof,
  'paused': instance.paused,
  'firstDay': instance.firstDay,
  'pictureKey': instance.pictureKey,
  'challengeId': instance.challengeId,
  'startsOn': instance.startsOn,
  'endsOn': instance.endsOn,
};
