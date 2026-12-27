// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quest_asks_res.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

QuestAsksRes _$QuestAsksResFromJson(Map<String, dynamic> json) => QuestAsksRes(
  asks: (json['asks'] as List<dynamic>?)
      ?.map((e) => QuestAskRes.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$QuestAsksResToJson(QuestAsksRes instance) =>
    <String, dynamic>{'asks': instance.asks};
