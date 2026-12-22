// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'join_circle_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JoinCircleRes _$JoinCircleResFromJson(Map<String, dynamic> json) =>
    JoinCircleRes(
      id: json['id'] as String,
      owner: UserRefRes.fromJson(json['owner'] as Map<String, dynamic>),
      memberCount: (json['memberCount'] as num).toInt(),
      name: json['name'] as String?,
      members: (json['members'] as List<dynamic>?)
          ?.map((e) => UserRefRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$JoinCircleResToJson(JoinCircleRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'owner': instance.owner,
      'members': instance.members,
      'memberCount': instance.memberCount,
    };
