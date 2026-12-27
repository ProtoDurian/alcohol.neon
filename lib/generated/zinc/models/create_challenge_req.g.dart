// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'create_challenge_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CreateChallengeReq _$CreateChallengeReqFromJson(Map<String, dynamic> json) =>
    CreateChallengeReq(
      lengthDays: (json['lengthDays'] as num).toInt(),
      allowNfc: json['allowNfc'] as bool,
      allowStrava: json['allowStrava'] as bool,
      autoLetIn: json['autoLetIn'] as bool,
      name: json['name'] as String?,
      cover: json['cover'] as String?,
      habit: json['habit'] as String?,
      goalAmount: (json['goalAmount'] as num?)?.toDouble(),
      goalUnit: json['goalUnit'] as String?,
      activity: json['activity'] as String?,
      daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      timezone: json['timezone'] as String?,
      shareDone: json['shareDone'] as bool?,
      allowGrace: json['allowGrace'] as bool?,
    );

Map<String, dynamic> _$CreateChallengeReqToJson(CreateChallengeReq instance) =>
    <String, dynamic>{
      'name': instance.name,
      'cover': instance.cover,
      'habit': instance.habit,
      'goalAmount': instance.goalAmount,
      'goalUnit': instance.goalUnit,
      'activity': instance.activity,
      'daysOfWeek': instance.daysOfWeek,
      'lengthDays': instance.lengthDays,
      'allowNfc': instance.allowNfc,
      'allowStrava': instance.allowStrava,
      'autoLetIn': instance.autoLetIn,
      'timezone': instance.timezone,
      'shareDone': instance.shareDone,
      'allowGrace': instance.allowGrace,
    };
