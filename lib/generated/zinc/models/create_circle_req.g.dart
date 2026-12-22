// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'create_circle_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CreateCircleReq _$CreateCircleReqFromJson(Map<String, dynamic> json) =>
    CreateCircleReq(
      name: json['name'] as String?,
      inviteUserIds: (json['inviteUserIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$CreateCircleReqToJson(CreateCircleReq instance) =>
    <String, dynamic>{
      'name': instance.name,
      'inviteUserIds': instance.inviteUserIds,
    };
