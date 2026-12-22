// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'challenge_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChallengeRes _$ChallengeResFromJson(Map<String, dynamic> json) => ChallengeRes(
  id: json['id'] as String,
  circleId: json['circleId'] as String,
  host: UserRefRes.fromJson(json['host'] as Map<String, dynamic>),
  weeks: (json['weeks'] as num).toInt(),
  checks: (json['checks'] as num).toInt(),
  joinDeadline: DateTime.parse(json['joinDeadline'] as String),
  openToLink: json['openToLink'] as bool,
  streak: StreakRes.fromJson(json['streak'] as Map<String, dynamic>),
  me: MeRes.fromJson(json['me'] as Map<String, dynamic>),
  circleName: json['circleName'] as String?,
  task: json['task'] as String?,
  daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  startDate: json['startDate'] as String?,
  endDate: json['endDate'] as String?,
  status: json['status'] as String?,
  day: json['day'] == null
      ? null
      : TeamDayRes.fromJson(json['day'] as Map<String, dynamic>),
  waitingDates: (json['waitingDates'] as List<dynamic>?)
      ?.map((e) => WaitingDateRes.fromJson(e as Map<String, dynamic>))
      .toList(),
  participants: (json['participants'] as List<dynamic>?)
      ?.map((e) => ParticipantRes.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$ChallengeResToJson(ChallengeRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'circleId': instance.circleId,
      'circleName': instance.circleName,
      'host': instance.host,
      'task': instance.task,
      'daysOfWeek': instance.daysOfWeek,
      'startDate': instance.startDate,
      'endDate': instance.endDate,
      'weeks': instance.weeks,
      'checks': instance.checks,
      'joinDeadline': instance.joinDeadline.toIso8601String(),
      'openToLink': instance.openToLink,
      'status': instance.status,
      'streak': instance.streak,
      'me': instance.me,
      'day': instance.day,
      'waitingDates': instance.waitingDates,
      'participants': instance.participants,
    };
