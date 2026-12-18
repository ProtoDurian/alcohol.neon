import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';

/// A date's line in Team history, from zinc's result. Never names someone
/// for missing.
String historyLine(HistoryDateRes d) => switch (d.result) {
  'everyone_finished' => 'Everyone finished',
  'held' => 'Streak held',
  'reset' => 'Streak reset',
  'upcoming' => 'Next walk',
  _ => 'Waiting for checks',
};

/// One person's status on a past date. Only my own row says grace day.
String historyStatus(String status) => switch (status) {
  'done' => 'Done',
  'grace_used' => 'Grace day used',
  'protected' => 'Protected',
  'missed' => 'Missed',
  'not_scheduled' || 'waiting' => 'Upcoming',
  _ => 'Waiting',
};

/// Team history: each challenge date in each person's locked time zone,
/// newest first. Tap a date to see each person's status.
class HistoryView extends StatefulWidget {
  final String challengeId;
  const HistoryView({super.key, required this.challengeId});

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  late final QuestApi _api = QuestApi.of(context);

  Future<Result<(ChallengeRes, List<HistoryDateRes>)>> _load() async {
    final (ch, h) = await (
      _api.challenges.get(_api.userId, widget.challengeId),
      _api.challenges.history(_api.userId, widget.challengeId),
    ).wait;
    return switch ((ch, h)) {
      (Ok(value: final c), Ok(value: final d)) => Ok((c, d)),
      (Err(:final problem), _) || (_, Err(:final problem)) => Err(problem),
    };
  }

  @override
  Widget build(BuildContext context) =>
      QuestLoad<(ChallengeRes, List<HistoryDateRes>)>(
        load: _load,
        page: (c) => GlassPage(title: 'Team history', plain: true, children: c),
        builder: (context, data, reload) {
          final (ch, dates) = data;
          final c = QuestColors.of(context);
          final waiting = ch.waitingDates.isEmpty
              ? null
              : ch.waitingDates.first;
          return GlassPage(
            title: 'Team history',
            plain: true,
            onRefresh: reload,
            children: [
              QuestTitle(ch.task),
              QuestText(
                'Each ${taskNoun(ch.task)} counts on the same date in each '
                'person’s fixed time zone.',
              ),
              if (waiting != null && ch.day != null)
                QuestNotice(
                  text:
                      '${weekdayName(ch.day!.date)} for you · '
                      '${weekdayName(waiting.date)} is still waiting for '
                      '${waiting.waitingFor} '
                      '${plural('check', waiting.waitingFor)}.',
                ),
              QuestCard([
                for (final d in dates)
                  GlassRow(
                    leading: IconTile(
                      d.result == 'held'
                          ? Icons.shield_outlined
                          : Icons.event_available_rounded,
                      d.result == 'held' ? c.blue : c.green,
                    ),
                    title: dayDate(d.date),
                    subtitle: historyLine(d),
                    large: true,
                    chevron: true,
                    onTap: () => showGlassSheet<void>(
                      context,
                      (_) => QuestSheet(
                        title: shortDate(d.date),
                        children: [
                          QuestCard([
                            for (final m in d.members)
                              personRow(
                                m.user,
                                me: m.user.userId == _api.userId,
                                subtitle: historyStatus(m.status),
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ),
              ]),
            ],
          );
        },
      );
}
