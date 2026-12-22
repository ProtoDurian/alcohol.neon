// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'participant_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ParticipantRes _$ParticipantResFromJson(Map<String, dynamic> json) =>
    ParticipantRes(
      user: UserRefRes.fromJson(json['user'] as Map<String, dynamic>),
      status: json['status'] as String?,
    );

Map<String, dynamic> _$ParticipantResToJson(ParticipantRes instance) =>
    <String, dynamic>{'user': instance.user, 'status': instance.status};
