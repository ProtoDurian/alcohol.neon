import 'dart:convert';

import '../../data/inbox_repository.dart';
import '../quests/quest_target.dart';

/// What a notification lets the user do, decoded from its `kind` and its
/// `data` JSON text. Unknown kinds or unreadable data are [PlainNotice].
sealed class InboxKind {
  const InboxKind();
}

/// `friend_request` `{ requestId }` (zinc sends this kind only while the
/// request is pending): Accept / Decline inline.
class FriendRequestNotice extends InboxKind {
  final String requestId;
  const FriendRequestNotice(this.requestId);
}

/// `friend_accepted` `{ friendUserId }`.
class FriendAcceptedNotice extends InboxKind {
  final String friendUserId;
  const FriendAcceptedNotice(this.friendUserId);
}

/// `friend_missed` `{ habitId, userId, localDate }`.
class FriendMissedNotice extends InboxKind {
  final String userId;
  final String? habitId;
  final String? localDate;
  const FriendMissedNotice(this.userId, {this.habitId, this.localDate});
}

/// `freeze_policy`: a server notice about freezes. Title and body only.
class FreezePolicyNotice extends InboxKind {
  const FreezePolicyNotice();
}

/// A friend quest item (circle and challenge kinds); taps open [target].
class QuestInboxNotice extends InboxKind {
  final QuestTarget target;
  const QuestInboxNotice(this.target);
}

class PlainNotice extends InboxKind {
  const PlainNotice();
}

InboxKind inboxKindOf(InboxNotificationRes n) {
  Map<String, Object?> data;
  try {
    final decoded = n.data == null ? null : jsonDecode(n.data!);
    data = decoded is Map<String, Object?> ? decoded : const {};
  } catch (_) {
    data = const {};
  }
  String? str(String key) {
    final v = data[key];
    return v is String && v.isNotEmpty ? v : null;
  }

  switch (n.kind) {
    case 'friend_request':
      final id = str('requestId');
      return id == null ? const PlainNotice() : FriendRequestNotice(id);
    case 'friend_accepted':
      final friend = str('friendUserId') ?? n.actorUserId;
      return friend == null
          ? const PlainNotice()
          : FriendAcceptedNotice(friend);
    case 'friend_missed':
      final user = str('userId') ?? n.actorUserId;
      return user == null
          ? const PlainNotice()
          : FriendMissedNotice(
              user,
              habitId: str('habitId'),
              localDate: str('localDate'),
            );
    case 'freeze_policy':
      return const FreezePolicyNotice();
    default:
      final target = questTarget(
        n.kind,
        questData(data),
        title: n.title,
      );
      return target == null ? const PlainNotice() : QuestInboxNotice(target);
  }
}
