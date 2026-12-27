// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'update_me_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

UpdateMeReq _$UpdateMeReqFromJson(Map<String, dynamic> json) => UpdateMeReq(
  muted: json['muted'] as bool?,
  ownGoal: (json['ownGoal'] as num?)?.toDouble(),
  clearOwnGoal: json['clearOwnGoal'] as bool?,
  shareDone: json['shareDone'] as bool?,
);

Map<String, dynamic> _$UpdateMeReqToJson(UpdateMeReq instance) =>
    <String, dynamic>{
      'muted': instance.muted,
      'ownGoal': instance.ownGoal,
      'clearOwnGoal': instance.clearOwnGoal,
      'shareDone': instance.shareDone,
    };
