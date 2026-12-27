// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinRes _$JoinResFromJson(Map<String, dynamic> json) => JoinRes(
  challengeId: json['challengeId'] as String,
  status: json['status'] as String?,
  habitId: json['habitId'] as String?,
);

Map<String, dynamic> _$JoinResToJson(JoinRes instance) => <String, dynamic>{
  'challengeId': instance.challengeId,
  'status': instance.status,
  'habitId': instance.habitId,
};
