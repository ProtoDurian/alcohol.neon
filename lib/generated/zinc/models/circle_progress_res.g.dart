// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_progress_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleProgressRes _$CircleProgressResFromJson(Map<String, dynamic> json) =>
    CircleProgressRes(
      isSelf: json['isSelf'] as bool,
      doneCount: (json['doneCount'] as num).toInt(),
      scheduledCount: (json['scheduledCount'] as num).toInt(),
      userId: json['userId'] as String?,
      username: json['username'] as String?,
      date: json['date'] as String?,
    );

Map<String, dynamic> _$CircleProgressResToJson(CircleProgressRes instance) =>
    <String, dynamic>{
      'userId': instance.userId,
      'username': instance.username,
      'isSelf': instance.isSelf,
      'date': instance.date,
      'doneCount': instance.doneCount,
      'scheduledCount': instance.scheduledCount,
    };
