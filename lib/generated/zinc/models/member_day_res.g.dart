// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'member_day_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MemberDayRes _$MemberDayResFromJson(Map<String, dynamic> json) => MemberDayRes(
  user: UserRefRes.fromJson(json['user'] as Map<String, dynamic>),
  nudged: json['nudged'] as bool,
  canNudge: json['canNudge'] as bool,
  status: json['status'] as String?,
  nudgeDelivery: json['nudgeDelivery'] as String?,
);

Map<String, dynamic> _$MemberDayResToJson(MemberDayRes instance) =>
    <String, dynamic>{
      'user': instance.user,
      'status': instance.status,
      'nudged': instance.nudged,
      'canNudge': instance.canNudge,
      'nudgeDelivery': instance.nudgeDelivery,
    };
