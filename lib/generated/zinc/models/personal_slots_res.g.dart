// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'personal_slots_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PersonalSlotsRes _$PersonalSlotsResFromJson(Map<String, dynamic> json) =>
    PersonalSlotsRes(
      used: (json['used'] as num).toInt(),
      limit: (json['limit'] as num?)?.toInt(),
    );

Map<String, dynamic> _$PersonalSlotsResToJson(PersonalSlotsRes instance) =>
    <String, dynamic>{'used': instance.used, 'limit': instance.limit};
