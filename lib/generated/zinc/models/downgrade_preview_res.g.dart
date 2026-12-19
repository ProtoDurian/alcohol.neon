// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'downgrade_preview_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DowngradePreviewRes _$DowngradePreviewResFromJson(Map<String, dynamic> json) =>
    DowngradePreviewRes(
      tier: json['tier'] as String?,
      habitsMax: (json['habitsMax'] as num?)?.toInt(),
      habits: (json['habits'] as List<dynamic>?)
          ?.map((e) => DowngradeHabitRes.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$DowngradePreviewResToJson(
  DowngradePreviewRes instance,
) => <String, dynamic>{
  'tier': instance.tier,
  'habitsMax': instance.habitsMax,
  'habits': instance.habits,
};
