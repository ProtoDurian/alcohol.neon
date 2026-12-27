// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'challenge_list_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChallengeListRes _$ChallengeListResFromJson(Map<String, dynamic> json) =>
    ChallengeListRes(
      quests: (json['quests'] as List<dynamic>?)
          ?.map((e) => ChallengeRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$ChallengeListResToJson(ChallengeListRes instance) =>
    <String, dynamic>{'quests': instance.quests};
