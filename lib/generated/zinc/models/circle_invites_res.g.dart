// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_invites_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleInvitesRes _$CircleInvitesResFromJson(Map<String, dynamic> json) =>
    CircleInvitesRes(
      invites: (json['invites'] as List<dynamic>?)
          ?.map((e) => PendingInviteRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$CircleInvitesResToJson(CircleInvitesRes instance) =>
    <String, dynamic>{'invites': instance.invites};
