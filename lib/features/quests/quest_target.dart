import 'dart:convert';

/// Where a friend quest push or Inbox item opens, from its `kind` and data.
sealed class QuestTarget {
  const QuestTarget();
}

/// The join screen for a circle invite (maybe combined with a challenge).
class JoinInviteTarget extends QuestTarget {
  final String inviteId;
  const JoinInviteTarget(this.inviteId);
}

/// The join screen for a challenge in a circle I'm already in.
class JoinChallengeTarget extends QuestTarget {
  final String challengeId;
  const JoinChallengeTarget(this.challengeId);
}

/// A challenge page: today's check, the team and nudges.
class ChallengeTarget extends QuestTarget {
  final String challengeId;
  const ChallengeTarget(this.challengeId);
}

/// Team history, for a confirmed or past date.
class HistoryTarget extends QuestTarget {
  final String challengeId;
  const HistoryTarget(this.challengeId);
}

class ResultsTarget extends QuestTarget {
  final String challengeId;
  const ResultsTarget(this.challengeId);
}

/// Waiting to start, which also shows \"We needed 2 people\".
class WaitingTarget extends QuestTarget {
  final String challengeId;
  const WaitingTarget(this.challengeId);
}

class CircleTarget extends QuestTarget {
  final String circleId;
  const CircleTarget(this.circleId);
}

/// The Friends tab, when the thing to open is gone (removed from a circle).
class FriendsTarget extends QuestTarget {
  const FriendsTarget();
}

/// The owner's link, `/c/{code}`.
class JoinLinkTarget extends QuestTarget {
  final String code;
  const JoinLinkTarget(this.code);
}

/// Reads [data] as an FCM data map or an Inbox item's JSON text.
Map<String, String> questData(Object? data) {
  Object? raw = data;
  if (raw is String) {
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      return const {};
    }
  }
  if (raw is! Map) return const {};
  return {
    for (final e in raw.entries)
      if (e.value != null && '${e.value}'.isNotEmpty) '${e.key}': '${e.value}',
  };
}

/// The screen for a friend quest [kind]; null for kinds that aren't friend
/// quests (they keep their existing behaviour). A `challenge_day` item whose
/// [title] says the date is final (Streak +1, held, reset) opens history
/// instead of today's check.
QuestTarget? questTarget(String kind, Map<String, String> d, {String? title}) {
  final challenge = d['challengeId'];
  final circle = d['circleId'];
  switch (kind) {
    case 'circle_invite':
      final invite = d['inviteId'];
      return invite == null ? null : JoinInviteTarget(invite);
    case 'challenge_invite':
      return challenge == null ? null : JoinChallengeTarget(challenge);
    case 'challenge_day':
      if (challenge == null) return null;
      final confirmed =
          title != null &&
          (title.startsWith('Streak +1') ||
              title.startsWith('Streak held') ||
              title.startsWith('Streak reset'));
      return confirmed
          ? HistoryTarget(challenge)
          : ChallengeTarget(challenge);
    case 'challenge_started':
      return challenge == null ? null : ChallengeTarget(challenge);
    case 'challenge_grace_used':
      return challenge == null ? null : ChallengeTarget(challenge);
    case 'challenge_cancelled':
      return challenge == null ? null : WaitingTarget(challenge);
    case 'challenge_results':
      return challenge == null ? null : ResultsTarget(challenge);
    case 'circle_owner':
      return circle == null ? null : CircleTarget(circle);
    case 'circle_removed':
      return const FriendsTarget();
    default:
      return null;
  }
}
