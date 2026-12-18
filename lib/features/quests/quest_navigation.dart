import 'package:flutter/material.dart';

import 'challenge_view.dart';
import 'circle_view.dart';
import 'history_view.dart';
import 'join_view.dart';
import 'quest_target.dart';
import 'results_view.dart';
import 'waiting_view.dart';

/// The page for [target]; null when it only needs the Friends tab.
Widget? questPage(QuestTarget target) => switch (target) {
  JoinInviteTarget(:final inviteId) => JoinView(inviteId: inviteId),
  JoinChallengeTarget(:final challengeId) => WaitingView(
    challengeId: challengeId,
  ),
  JoinLinkTarget(:final code) => JoinView(code: code),
  ChallengeTarget(:final challengeId) => ChallengeView(
    challengeId: challengeId,
  ),
  HistoryTarget(:final challengeId) => HistoryView(challengeId: challengeId),
  ResultsTarget(:final challengeId) => ResultsView(challengeId: challengeId),
  WaitingTarget(:final challengeId) => WaitingView(challengeId: challengeId),
  CircleTarget(:final circleId) => CircleView(circleId: circleId),
  FriendsTarget() => null,
};

/// Opens [target] on [context]'s navigator.
Future<void> openQuestTarget(BuildContext context, QuestTarget target) async {
  final page = questPage(target);
  if (page == null) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}
