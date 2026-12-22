// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plan_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PlanRes _$PlanResFromJson(Map<String, dynamic> json) => PlanRes(
  priceCents: (json['priceCents'] as num).toInt(),
  habitsUnlimited: json['habitsUnlimited'] as bool,
  skipsMonthly: (json['skipsMonthly'] as num).toInt(),
  vacationWindowsYearly: (json['vacationWindowsYearly'] as num).toInt(),
  freezeBase: (json['freezeBase'] as num).toInt(),
  key: json['key'] as String?,
  currency: json['currency'] as String?,
  habitsMax: (json['habitsMax'] as num?)?.toInt(),
  vacationMaxDays: (json['vacationMaxDays'] as num?)?.toInt(),
  freezePolicy: json['freezePolicy'] as String?,
  features: (json['features'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList(),
  challengesMax: (json['challengesMax'] as num?)?.toInt(),
  storeProductId: json['storeProductId'] as String?,
  storeBasePlanId: json['storeBasePlanId'] as String?,
);

Map<String, dynamic> _$PlanResToJson(PlanRes instance) => <String, dynamic>{
  'key': instance.key,
  'priceCents': instance.priceCents,
  'currency': instance.currency,
  'habitsMax': instance.habitsMax,
  'habitsUnlimited': instance.habitsUnlimited,
  'skipsMonthly': instance.skipsMonthly,
  'vacationWindowsYearly': instance.vacationWindowsYearly,
  'freezeBase': instance.freezeBase,
  'vacationMaxDays': instance.vacationMaxDays,
  'freezePolicy': instance.freezePolicy,
  'features': instance.features,
  'challengesMax': instance.challengesMax,
  'storeProductId': instance.storeProductId,
  'storeBasePlanId': instance.storeBasePlanId,
};
