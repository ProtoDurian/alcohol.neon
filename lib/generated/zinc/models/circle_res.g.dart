// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleRes _$CircleResFromJson(Map<String, dynamic> json) => CircleRes(
  id: json['id'] as String,
  owner: UserRefRes.fromJson(json['owner'] as Map<String, dynamic>),
  isOwner: json['isOwner'] as bool,
  challenges: CircleChallengesRes.fromJson(
    json['challenges'] as Map<String, dynamic>,
  ),
  name: json['name'] as String?,
  members: (json['members'] as List<dynamic>?)
      ?.map((e) => CircleMemberRes.fromJson(e as Map<String, dynamic>))
      .toList(),
  pendingInvites: (json['pendingInvites'] as List<dynamic>?)
      ?.map((e) => PendingInviteRes.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$CircleResToJson(CircleRes instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'owner': instance.owner,
  'isOwner': instance.isOwner,
  'members': instance.members,
  'pendingInvites': instance.pendingInvites,
  'challenges': instance.challenges,
};
