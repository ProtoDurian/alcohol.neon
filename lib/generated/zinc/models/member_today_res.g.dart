// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'member_today_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MemberTodayRes _$MemberTodayResFromJson(Map<String, dynamic> json) =>
    MemberTodayRes(
      user: UserRefRes.fromJson(json['user'] as Map<String, dynamic>),
      nudged: json['nudged'] as bool,
      canNudge: json['canNudge'] as bool,
      status: json['status'] as String?,
    );

Map<String, dynamic> _$MemberTodayResToJson(MemberTodayRes instance) =>
    <String, dynamic>{
      'user': instance.user,
      'status': instance.status,
      'nudged': instance.nudged,
      'canNudge': instance.canNudge,
    };
