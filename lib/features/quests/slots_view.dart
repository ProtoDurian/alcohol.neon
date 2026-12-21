import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import '../subscription/tier.dart';
import 'challenge_view.dart';
import 'push_permission_view.dart';
import 'quest_api.dart';
import 'quest_widgets.dart';
import 'waiting_view.dart';

/// Your plan's challenge slots, separate from personal habits, and the
/// challenges using them.
class SlotsView extends StatefulWidget {
  const SlotsView({super.key});

  @override
  State<SlotsView> createState() => _SlotsViewState();
}

class _SlotsViewState extends State<SlotsView> {
  late final QuestApi _api = QuestApi.of(context);

  Future<Result<(SlotsRes, MyCirclesRes)>> _load() async {
    final (slots, mine) = await (
      _api.challenges.slots(_api.userId),
      _api.circles.mine(_api.userId),
    ).wait;
    return switch ((slots, mine)) {
      (Ok(value: final s), Ok(value: final m)) => Ok((s, m)),
      (Err(:final problem), _) || (_, Err(:final problem)) => Err(problem),
    };
  }

  @override
  Widget build(BuildContext context) => QuestLoad<(SlotsRes, MyCirclesRes)>(
    load: _load,
    page: (c) => GlassPage(title: 'Your plan', plain: true, children: c),
    builder: (context, data, reload) {
      final (slots, mine) = data;
      return GlassPage(
        title: 'Your plan',
        plain: true,
        children: [
          const QuestTitle('Your plan'),
          GlassHeading('${tierLabel(slots.tier)} plan', large: true),
          SlotCard(slots),
          const GlassHeading('Challenges', large: true),
          QuestCard([
            for (final c in mine.circles)
              for (final ch in c.challenges)
                // Active ones carry today's count; upcoming ones I joined
                // already hold a slot too.
                if (ch.today != null || ChallengeHabits.joined.contains(ch.id))
                  GlassRow(
                    leading: IconTile(
                      habitIcon(ch.task, null),
                      QuestColors.of(context).green,
                    ),
                    title: ch.task,
                    subtitle: ch.today == null
                        ? '${c.name} · Waiting to start'
                        : '${c.name} · ${ch.today!.done} of ${ch.today!.taking} done',
                    large: true,
                    chevron: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ch.today == null
                            ? WaitingView(challengeId: ch.id)
                            : ChallengeView(challengeId: ch.id),
                      ),
                    ),
                  ),
            GlassRow(
              leading: IconTile(
                Icons.calendar_month_rounded,
                QuestColors.of(context).blue,
              ),
              title: 'Upcoming invites',
              subtitle: 'No slot used until you join',
              large: true,
            ),
          ]),
          textButton(
            'Notification settings',
            () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PushPermissionView()),
            ),
          ),
        ],
      );
    },
  );
}

/// "Challenges 1 of 2" and "Personal habits 2 of 2", side by side in one
/// card so it's clear they're separate.
class SlotCard extends StatelessWidget {
  final SlotsRes slots;
  const SlotCard(this.slots, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = QuestColors.of(context);
    Widget count(String s) => Text(
      s,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    );
    return QuestCard([
      GlassRow(
        leading: IconTile(Icons.group_outlined, c.green),
        title: 'Challenges',
        subtitle: '${tierLabel(slots.tier)} · Separate from personal habits',
        large: true,
        trailing: count('${slots.used} of ${slots.limit}'),
      ),
      if (slots.personalUsed != null)
        GlassRow(
          leading: IconTile(Icons.task_alt_rounded, c.blue),
          title: 'Personal habits',
          subtitle: 'Your own habits',
          large: true,
          trailing: count(
            '${slots.personalUsed} of ${slots.personalLimit ?? '∞'}',
          ),
        ),
    ]);
  }
}
