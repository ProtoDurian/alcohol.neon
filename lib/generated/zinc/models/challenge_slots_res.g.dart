// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'challenge_slots_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ChallengeSlotsRes _$ChallengeSlotsResFromJson(Map<String, dynamic> json) =>
    ChallengeSlotsRes(
      used: (json['used'] as num).toInt(),
      limit: (json['limit'] as num).toInt(),
      personal: PersonalSlotsRes.fromJson(
        json['personal'] as Map<String, dynamic>,
      ),
      tier: json['tier'] as String?,
      nextOpensOn: json['nextOpensOn'] as String?,
    );

Map<String, dynamic> _$ChallengeSlotsResToJson(ChallengeSlotsRes instance) =>
    <String, dynamic>{
      'tier': instance.tier,
      'used': instance.used,
      'limit': instance.limit,
      'nextOpensOn': instance.nextOpensOn,
      'personal': instance.personal,
    };
