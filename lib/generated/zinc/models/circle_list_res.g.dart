// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_list_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleListRes _$CircleListResFromJson(Map<String, dynamic> json) =>
    CircleListRes(
      invites: (json['invites'] as List<dynamic>?)
          ?.map((e) => CircleInviteRes.fromJson(e as Map<String, dynamic>))
          .toList(),
      circles: (json['circles'] as List<dynamic>?)
          ?.map((e) => CircleCardRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$CircleListResToJson(CircleListRes instance) =>
    <String, dynamic>{'invites': instance.invites, 'circles': instance.circles};
