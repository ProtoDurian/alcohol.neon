// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'circle_challenges_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CircleChallengesRes _$CircleChallengesResFromJson(Map<String, dynamic> json) =>
    CircleChallengesRes(
      upcoming: (json['upcoming'] as List<dynamic>?)
          ?.map((e) => ChallengeSummaryRes.fromJson(e as Map<String, dynamic>))
          .toList(),
      active: (json['active'] as List<dynamic>?)
          ?.map((e) => ChallengeSummaryRes.fromJson(e as Map<String, dynamic>))
          .toList(),
      past: (json['past'] as List<dynamic>?)
          ?.map((e) => ChallengeSummaryRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$CircleChallengesResToJson(
  CircleChallengesRes instance,
) => <String, dynamic>{
  'upcoming': instance.upcoming,
  'active': instance.active,
  'past': instance.past,
};
