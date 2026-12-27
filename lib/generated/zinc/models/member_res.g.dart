// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'member_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MemberRes _$MemberResFromJson(Map<String, dynamic> json) => MemberRes(
  user: UserRefRes.fromJson(json['user'] as Map<String, dynamic>),
  isHost: json['isHost'] as bool,
  joinedAt: DateTime.parse(json['joinedAt'] as String),
);

Map<String, dynamic> _$MemberResToJson(MemberRes instance) => <String, dynamic>{
  'user': instance.user,
  'isHost': instance.isHost,
  'joinedAt': instance.joinedAt.toIso8601String(),
};
