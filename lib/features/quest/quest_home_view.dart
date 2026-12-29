import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/friend_repository.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/quest_ask_res.dart';
import '../../session/session_controller.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';
import '../friends/friends_view.dart';
import 'quest_copy.dart';
import 'quest_home_controller.dart';
import 'quest_navigation.dart';
import 'quest_scaffold.dart';
import 'quest_style.dart';
import 'wisp_board.dart';

/// The Friends tab, "One list": my quests on top, "Start a quest", then my
/// friends. With no quest yet, Wisp holds the blackboard.
class QuestHomeView extends StatelessWidget {
  const QuestHomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (ctx) {
        final session = ctx.read<SessionController>();
        final api = session.auth.makeApiClient();
        return QuestHomeController(
          QuestRepository(api),
          FriendRepository(api),
          session.userId ?? '',
        )..load();
      },
      child: const QuestHomeBody(),
    );
  }
}

/// How many quests show before "See all".
const questsShown = 5;

/// How many friends show before "See all".
const friendsShown = 5;

/// The tab's content, under a [QuestHomeController].
class QuestHomeBody extends StatelessWidget {
  const QuestHomeBody({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<QuestHomeController>();
    final k = QuestInk.of(context);
    Future<void> reloadAfter(Future<void> nav) async {
      await nav;
      await c.load();
    }

    final addFriend = IconButton(
      tooltip: 'Add a friend',
      onPressed: () => reloadAfter(
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const FriendsView())),
      ),
      icon: Icon(Icons.person_add_alt_1_outlined, color: k.acc, size: 26),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    );

    final children = switch (c.phase) {
      QuestHomePhase.loading => const [
        SizedBox(height: 320, child: AppLoader()),
      ],
      QuestHomePhase.error => [
        ErrorPage(
          problem: c.error!,
          screen: 'quest_home',
          doing: 'open Friends',
          onRetry: c.load,
        ),
      ],
      QuestHomePhase.ready => _content(context, c, reloadAfter),
    };
    return QuestScaffold(
      title: 'Friends',
      tab: true,
      action: Transform.translate(offset: const Offset(6, 0), child: addFriend),
      onRefresh: c.phase == QuestHomePhase.ready ? c.load : null,
      children: children,
    );
  }

  List<Widget> _content(
    BuildContext context,
    QuestHomeController c,
    Future<void> Function(Future<void>) reloadAfter,
  ) {
    final empty = c.quests.isEmpty && c.asks.isEmpty;
    final start = QuestButton(
      'Start a quest',
      icon: Icons.add_rounded,
      secondary: c.asks.isNotEmpty && c.quests.isEmpty,
      onPressed: () => reloadAfter(openStartQuest(context)),
    );
    return [
      if (empty) ...[
        const SizedBox(height: 8),
        const Center(child: WispBoard()),
        const SizedBox(height: 22),
        start,
        QuestTextButton(
          'I have an invite',
          onPressed: () => reloadAfter(openInviteCode(context)),
        ),
      ] else ...[
        for (final ask in c.asks) _AskCard(ask: ask, c: c, reload: reloadAfter),
        if (c.quests.isNotEmpty) ...[
          const QuestSection('Quests'),
          QuestList(quests: c.quests, reload: reloadAfter),
        ],
        const SizedBox(height: 12),
        start,
      ],
      _Friends(c: c, reload: reloadAfter, roomy: empty),
    ];
  }
}

/// Quest rows: cover, name, today's faces and the streak note. The tab
/// shows the first few and "See all"; [all] shows every quest.
class QuestList extends StatelessWidget {
  final List<ChallengeRes> quests;
  final Future<void> Function(Future<void>) reload;
  final bool all;
  const QuestList({
    super.key,
    required this.quests,
    required this.reload,
    this.all = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final shown = all ? quests : quests.take(questsShown).toList();
    return QuestCard.list(
      child: QuestRows(
        children: [
          for (final q in shown)
            _Tap(
              label: questRowLabel(q),
              onTap: () => reload(openQuest(context, q.id)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 76),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      QuestCover(cover: q.cover, habit: q.habit),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              q.name ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: QuestText.name(k),
                            ),
                            const SizedBox(height: 5),
                            FaceRow(questFaces(q)),
                          ],
                        ),
                      ),
                      if (q.status == 'active') ...[
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: StreakNote(q.streak.current),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (!all && quests.length > questsShown)
            _SeeAll(
              count: quests.length,
              onTap: () => reload(openAllQuests(context, quests)),
            ),
        ],
      ),
    );
  }
}

class _AskCard extends StatelessWidget {
  final QuestAskRes ask;
  final QuestHomeController c;
  final Future<void> Function(Future<void>) reload;
  const _AskCard({required this.ask, required this.c, required this.reload});

  Future<void> _notNow(BuildContext context) async {
    final problem = await c.notNow(ask);
    if (problem == null || !context.mounted) return;
    showErrorToast(
      context,
      problem,
      screen: 'quest_home',
      doing: 'answer ${ask.from.username ?? 'them'}',
      thing: 'quest',
      onRetry: () => _notNow(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final q = ask.quest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuestSection(QuestCopy.asksYou(ask.from.username ?? '')),
        QuestCard(
          child: Column(
            children: [
              Row(
                children: [
                  QuestCover(cover: q.cover, habit: q.habit),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(q.name ?? '', style: QuestText.heading(k)),
                        Text(
                          QuestCopy.taskAndLength(q.task, q.lengthDays),
                          style: QuestText.body(k),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: QuestButton(
                      'Join',
                      onPressed: ask.code == null
                          ? null
                          : () => reload(openJoin(context, ask.code!)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: QuestButton(
                      'Not now',
                      secondary: true,
                      busy: c.busy.contains(ask.id),
                      onPressed: () => _notNow(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Friends extends StatelessWidget {
  final QuestHomeController c;
  final Future<void> Function(Future<void>) reload;

  /// The empty tab: no friends yet shows "Add a friend" as a card.
  final bool roomy;
  const _Friends({required this.c, required this.reload, required this.roomy});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    Future<void> manage() => reload(
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const FriendsView())),
    );
    if (c.friends.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: QuestCard.list(
          onTap: manage,
          child: Semantics(
            button: true,
            label: 'Add a friend',
            child: ExcludeSemantics(
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: Icon(
                        Icons.person_add_alt_1_outlined,
                        color: k.acc,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Add a friend', style: QuestText.name(k)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: k.dash,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final shown = c.friends.take(friendsShown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const QuestSection('Friends'),
        QuestCard.list(
          child: QuestRows(
            children: [
              for (final f in shown)
                _Tap(
                  label: f.username,
                  onTap: manage,
                  child: SizedBox(
                    height: 58,
                    child: Row(
                      children: [
                        FaceRing(FaceRing.letterOf(f.username), size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            f.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: QuestText.name(k),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (c.friends.length > friendsShown)
                _SeeAll(count: c.friends.length, onTap: manage),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeeAll extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _SeeAll({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return _Tap(
      label: 'See all $count',
      onTap: onTap,
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            Expanded(
              child: Text(
                'See all $count',
                style: TextStyle(
                  color: k.acc,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.chevron_right_rounded, color: k.dash, size: 22),
            ),
          ],
        ),
      ),
    );
  }
}

/// A whole row as one button for screen readers.
class _Tap extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Widget child;
  const _Tap({required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        ),
      ),
    );
  }
}
