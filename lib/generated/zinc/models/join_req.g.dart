// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinReq _$JoinReqFromJson(Map<String, dynamic> json) => JoinReq(
  code: json['code'] as String?,
  timezone: json['timezone'] as String?,
  shareDone: json['shareDone'] as bool?,
);

Map<String, dynamic> _$JoinReqToJson(JoinReq instance) => <String, dynamic>{
  'code': instance.code,
  'timezone': instance.timezone,
  'shareDone': instance.shareDone,
};
