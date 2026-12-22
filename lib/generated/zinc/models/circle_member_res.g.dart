// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_member_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleMemberRes _$CircleMemberResFromJson(Map<String, dynamic> json) =>
    CircleMemberRes(
      user: UserRefRes.fromJson(json['user'] as Map<String, dynamic>),
      joinedAt: DateTime.parse(json['joinedAt'] as String),
      role: json['role'] as String?,
    );

Map<String, dynamic> _$CircleMemberResToJson(CircleMemberRes instance) =>
    <String, dynamic>{
      'user': instance.user,
      'role': instance.role,
      'joinedAt': instance.joinedAt.toIso8601String(),
    };
