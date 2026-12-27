// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'challenge_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChallengeRes _$ChallengeResFromJson(Map<String, dynamic> json) => ChallengeRes(
  id: json['id'] as String,
  lengthDays: (json['lengthDays'] as num).toInt(),
  allowNfc: json['allowNfc'] as bool,
  allowStrava: json['allowStrava'] as bool,
  autoLetIn: json['autoLetIn'] as bool,
  host: UserRefRes.fromJson(json['host'] as Map<String, dynamic>),
  streak: StreakRes.fromJson(json['streak'] as Map<String, dynamic>),
  grace: GraceRes.fromJson(json['grace'] as Map<String, dynamic>),
  me: MeRes.fromJson(json['me'] as Map<String, dynamic>),
  allowGrace: json['allowGrace'] as bool,
  name: json['name'] as String?,
  cover: json['cover'] as String?,
  habit: json['habit'] as String?,
  goalAmount: (json['goalAmount'] as num?)?.toDouble(),
  goalUnit: json['goalUnit'] as String?,
  activity: json['activity'] as String?,
  task: json['task'] as String?,
  daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  status: json['status'] as String?,
  startDate: json['startDate'] as String?,
  endDate: json['endDate'] as String?,
  dayNumber: (json['dayNumber'] as num?)?.toInt(),
  previousId: json['previousId'] as String?,
  nextId: json['nextId'] as String?,
  today: json['today'] == null
      ? null
      : TodayRes.fromJson(json['today'] as Map<String, dynamic>),
  members: (json['members'] as List<dynamic>?)
      ?.map((e) => MemberRes.fromJson(e as Map<String, dynamic>))
      .toList(),
  requests: (json['requests'] as List<dynamic>?)
      ?.map((e) => UserRefRes.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$ChallengeResToJson(ChallengeRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'cover': instance.cover,
      'habit': instance.habit,
      'goalAmount': instance.goalAmount,
      'goalUnit': instance.goalUnit,
      'activity': instance.activity,
      'task': instance.task,
      'daysOfWeek': instance.daysOfWeek,
      'lengthDays': instance.lengthDays,
      'allowNfc': instance.allowNfc,
      'allowStrava': instance.allowStrava,
      'autoLetIn': instance.autoLetIn,
      'status': instance.status,
      'startDate': instance.startDate,
      'endDate': instance.endDate,
      'dayNumber': instance.dayNumber,
      'host': instance.host,
      'previousId': instance.previousId,
      'nextId': instance.nextId,
      'streak': instance.streak,
      'grace': instance.grace,
      'me': instance.me,
      'today': instance.today,
      'members': instance.members,
      'requests': instance.requests,
      'allowGrace': instance.allowGrace,
    };
