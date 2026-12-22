// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'slots_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SlotsRes _$SlotsResFromJson(Map<String, dynamic> json) => SlotsRes(
  used: (json['used'] as num).toInt(),
  limit: (json['limit'] as num).toInt(),
  tier: json['tier'] as String?,
  nextOpensOn: json['nextOpensOn'] as String?,
);

Map<String, dynamic> _$SlotsResToJson(SlotsRes instance) => <String, dynamic>{
  'tier': instance.tier,
  'used': instance.used,
  'limit': instance.limit,
  'nextOpensOn': instance.nextOpensOn,
};
