// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quest_summary_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

QuestSummaryRes _$QuestSummaryResFromJson(Map<String, dynamic> json) =>
    QuestSummaryRes(
      id: json['id'] as String,
      lengthDays: (json['lengthDays'] as num).toInt(),
      allowNfc: json['allowNfc'] as bool,
      allowStrava: json['allowStrava'] as bool,
      autoLetIn: json['autoLetIn'] as bool,
      allowGrace: json['allowGrace'] as bool,
      name: json['name'] as String?,
      cover: json['cover'] as String?,
      task: json['task'] as String?,
      habit: json['habit'] as String?,
      goalAmount: (json['goalAmount'] as num?)?.toDouble(),
      goalUnit: json['goalUnit'] as String?,
      activity: json['activity'] as String?,
      daysOfWeek: (json['daysOfWeek'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      status: json['status'] as String?,
      startDate: json['startDate'] as String?,
    );

Map<String, dynamic> _$QuestSummaryResToJson(QuestSummaryRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'cover': instance.cover,
      'task': instance.task,
      'habit': instance.habit,
      'goalAmount': instance.goalAmount,
      'goalUnit': instance.goalUnit,
      'activity': instance.activity,
      'daysOfWeek': instance.daysOfWeek,
      'lengthDays': instance.lengthDays,
      'status': instance.status,
      'startDate': instance.startDate,
      'allowNfc': instance.allowNfc,
      'allowStrava': instance.allowStrava,
      'autoLetIn': instance.autoLetIn,
      'allowGrace': instance.allowGrace,
    };
