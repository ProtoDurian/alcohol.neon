import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/update_me_req.dart';
import '../../session/session_controller.dart';
import '../../widgets/error_card.dart';
import 'quest_glyph.dart';
import 'quest_scaffold.dart';
import 'quest_style.dart';
import 'quest_starters.dart' show goalText, ownGoalStep;

/// My settings in one quest, saved for each quest: share my done tick (a
/// Strava quest), my own goal, mute, and leave.
class QuestSettingsView extends StatefulWidget {
  final ChallengeRes quest;
  const QuestSettingsView({super.key, required this.quest});

  @override
  State<QuestSettingsView> createState() => _QuestSettingsViewState();
}

class _QuestSettingsViewState extends State<QuestSettingsView> {
  late ChallengeRes q = widget.quest;
  late final SessionController? session = context.read<SessionController?>();

  String get me => session?.userId ?? '';
  QuestRepository get repo => QuestRepository(session!.auth.makeApiClient());

  Future<void> save(UpdateMeReq req) async {
    if (session == null) return;
    final res = await repo.updateMe(me, q.id, req);
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        setState(() => q = value);
      case Err(:final problem):
        // Reload first: it may have worked. When my settings changed, it did.
        final before = jsonEncode(q.me.toJson());
        final fresh = await repo.get(me, q.id);
        if (!mounted) return;
        if (fresh case Ok(:final value)) {
          setState(() => q = value);
          if (jsonEncode(value.me.toJson()) != before) return;
        }
        showErrorToast(
          context,
          problem,
          screen: 'quest_settings',
          doing: 'save your setting',
          thing: 'quest',
          onRetry: () => save(req),
        );
    }
  }

  Future<void> ownGoal() async {
    final unit = q.goalUnit, base = q.goalAmount;
    if (unit == null || base == null) return;
    var value = q.me.ownGoal ?? base;
    final step = ownGoalStep(unit);
    final picked = await showQuestSheet<double>(
      context,
      title: 'My own goal',
      children: (ctx) => [
        StatefulBuilder(
          builder: (ctx, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Less',
                      onPressed: value - step < base
                          ? null
                          : () => set(() => value -= step),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    const SizedBox(width: 16),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 112),
                      child: HandText(
                        goalText(value, unit),
                        size: 56,
                        align: TextAlign.center,
                      ),
                    ),
                    const SizedBox(width: 16),
                    IconButton.filledTonal(
                      tooltip: 'More',
                      onPressed: () => set(() => value += step),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
              Text(
                'The streak only needs ${goalText(base, unit)}',
                textAlign: TextAlign.center,
                style: QuestText.body(QuestInk.of(ctx)),
              ),
              const SizedBox(height: 18),
              QuestButton(
                'Done',
                onPressed: () => Navigator.of(ctx).pop(value),
              ),
            ],
          ),
        ),
      ],
    );
    if (picked == null) return;
    await save(
      picked <= base
          ? const UpdateMeReq(clearOwnGoal: true)
          : UpdateMeReq(ownGoal: picked),
    );
  }

  Future<void> leave() async {
    final host = q.me.isHost && q.status == 'waiting';
    final ok = await showQuestSheet<bool>(
      context,
      title: host ? 'Stop this quest?' : 'Leave this quest?',
      children: (ctx) => [
        const SizedBox(height: 18),
        QuestButton(
          host ? 'Stop quest' : 'Leave',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
        QuestTextButton('Stay', onPressed: () => Navigator.of(ctx).pop(false)),
      ],
    );
    if (ok != true || session == null) return;
    final res = host ? await repo.cancel(me, q.id) : await repo.leave(me, q.id);
    if (!mounted) return;
    if (res is Ok) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final strava = q.allowStrava && q.me.canUseStrava;
    final goal = q.goalAmount != null && q.goalUnit != null;
    final rows = <Widget>[
      if (strava)
        QuestSetRow(
          // The official lockup is wide: it sits under the words so they
          // stay on one line.
          label: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Share my done tick'),
              SizedBox(height: 4),
              StravaMark(height: 11),
            ],
          ),
          trailing: QuestSwitch(
            label: 'Share my done tick',
            value: q.me.shareDone ?? false,
            onChanged: (v) => save(UpdateMeReq(shareDone: v)),
          ),
        ),
      if (goal)
        QuestSetRow(
          onTap: ownGoal,
          leading: const QuestGlyph(QuestGlyphKind.today),
          label: const Text('My own goal'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                goalText(q.me.ownGoal ?? q.goalAmount!, q.goalUnit!),
                style: TextStyle(fontSize: 15, color: k.muted),
              ),
              Icon(Icons.chevron_right_rounded, color: k.dash, size: 22),
            ],
          ),
        ),
      QuestSetRow(
        leading: const QuestGlyph(QuestGlyphKind.bell),
        label: const Text('Mute'),
        trailing: QuestSwitch(
          label: 'Mute',
          value: q.me.muted,
          onChanged: (v) => save(UpdateMeReq(muted: v)),
        ),
      ),
    ];
    return QuestScaffold(
      title: 'Quest settings',
      children: [
        QuestCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          child: Column(
            children: [
              for (final (i, r) in rows.indexed)
                i == 0
                    ? r
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: k.sep)),
                        ),
                        child: r,
                      ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        QuestTextButton(
          q.me.isHost && q.status == 'waiting' ? 'Stop quest' : 'Leave quest',
          onPressed: leave,
        ),
      ],
    );
  }
}
