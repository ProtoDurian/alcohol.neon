import 'package:flutter/material.dart';

import '../../generated/zinc/models/challenge_res.dart';
import 'quest_home_view.dart';
import 'quest_scaffold.dart';

/// "See all" from the Friends tab: every quest, going ones first.
class AllQuestsView extends StatelessWidget {
  final List<ChallengeRes> quests;
  const AllQuestsView({super.key, required this.quests});

  @override
  Widget build(BuildContext context) => QuestScaffold(
    title: 'Quests',
    children: [
      const SizedBox(height: 8),
      QuestList(quests: quests, reload: (f) => f, all: true),
    ],
  );
}
