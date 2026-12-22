// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'challenge_summary_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChallengeSummaryRes _$ChallengeSummaryResFromJson(Map<String, dynamic> json) =>
    ChallengeSummaryRes(
      id: json['id'] as String,
      joinedCount: (json['joinedCount'] as num).toInt(),
      isParticipant: json['isParticipant'] as bool,
      task: json['task'] as String?,
      status: json['status'] as String?,
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      together: (json['together'] as num?)?.toInt(),
      scheduledDays: (json['scheduledDays'] as num?)?.toInt(),
    );

Map<String, dynamic> _$ChallengeSummaryResToJson(
  ChallengeSummaryRes instance,
) => <String, dynamic>{
  'id': instance.id,
  'task': instance.task,
  'status': instance.status,
  'startDate': instance.startDate,
  'endDate': instance.endDate,
  'joinedCount': instance.joinedCount,
  'isParticipant': instance.isParticipant,
  'together': instance.together,
  'scheduledDays': instance.scheduledDays,
};
