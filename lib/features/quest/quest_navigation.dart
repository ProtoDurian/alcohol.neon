import 'package:flutter/material.dart';

import '../../generated/zinc/models/challenge_res.dart';
import 'all_quests_view.dart';
import 'invite_code_sheet.dart';
import 'join_quest_view.dart';
import 'quest_page_view.dart';
import 'start_quest_view.dart';

/// Every way into a quest screen, so tabs, pushes, links and widgets open
/// them the same way. Each completes when the screen closes.

Future<void> openQuest(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => QuestPageView(id: id)));

Future<void> openStartQuest(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const StartQuestView()));

/// An invite link's code: the join screen.
Future<void> openJoin(BuildContext context, String code) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => JoinQuestView(code: code)));

/// "I have an invite": paste a link or type a code, then the join screen.
Future<void> openInviteCode(BuildContext context) async {
  final code = await showInviteCodeSheet(context);
  if (code == null || !context.mounted) return;
  await openJoin(context, code);
}

Future<void> openAllQuests(BuildContext context, List<ChallengeRes> quests) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AllQuestsView(quests: quests)),
    );
