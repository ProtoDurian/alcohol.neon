// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_card_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleCardRes _$CircleCardResFromJson(Map<String, dynamic> json) =>
    CircleCardRes(
      id: json['id'] as String,
      owner: UserRefRes.fromJson(json['owner'] as Map<String, dynamic>),
      memberCount: (json['memberCount'] as num).toInt(),
      isOwner: json['isOwner'] as bool,
      name: json['name'] as String?,
      challenges: (json['challenges'] as List<dynamic>?)
          ?.map((e) => CircleChallengeRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$CircleCardResToJson(CircleCardRes instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'owner': instance.owner,
      'memberCount': instance.memberCount,
      'isOwner': instance.isOwner,
      'challenges': instance.challenges,
    };
