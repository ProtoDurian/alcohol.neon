// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'history_member_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

HistoryMemberRes _$HistoryMemberResFromJson(Map<String, dynamic> json) =>
    HistoryMemberRes(
      user: UserRefRes.fromJson(json['user'] as Map<String, dynamic>),
      status: json['status'] as String?,
    );

Map<String, dynamic> _$HistoryMemberResToJson(HistoryMemberRes instance) =>
    <String, dynamic>{'user': instance.user, 'status': instance.status};
