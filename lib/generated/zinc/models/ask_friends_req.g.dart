// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ask_friends_req.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AskFriendsReq _$AskFriendsReqFromJson(Map<String, dynamic> json) =>
    AskFriendsReq(
      userIds: (json['userIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$AskFriendsReqToJson(AskFriendsReq instance) =>
    <String, dynamic>{'userIds': instance.userIds};
