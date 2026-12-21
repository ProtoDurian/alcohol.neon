import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import 'challenge_view.dart';
import 'circle_view.dart';
import 'join_view.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';

/// Waiting to start: who joined, the join deadline, and Withdraw (or, for
/// the host, Cancel challenge) until the start. No checks or charges yet.
class WaitingView extends StatefulWidget {
  final String challengeId;
  final String? notice;
  const WaitingView({super.key, required this.challengeId, this.notice});

  @override
  State<WaitingView> createState() => _WaitingViewState();
}

class _WaitingViewState extends State<WaitingView> {
  late final QuestApi _api = QuestApi.of(context);

  @override
  Widget build(BuildContext context) => QuestLoad<ChallengeRes>(
    load: () => _api.challenges.get(_api.userId, widget.challengeId),
    page: (c) => GlassPage(title: 'Waiting to start', plain: true, children: c),
    builder: (context, ch, reload) {
      if (ch.status == 'active' || ch.status == 'ended') {
        return ChallengeView(challengeId: ch.id);
      }
      if (ch.status == 'cancelled') return CancelledView(task: ch.task);
      return _waiting(context, ch, reload);
    },
  );

  Widget _waiting(
    BuildContext context,
    ChallengeRes ch,
    Future<void> Function() reload,
  ) {
    final c = QuestColors.of(context);
    final tz = ch.me.timezone ?? 'UTC';
    final host = ch.host.userId == _api.userId;
    final shown = meFirst([
      for (final p in ch.participants)
        if (p.status == 'joined' || p.status == 'invited') p,
    ], (p) => p.user.userId == _api.userId);
    return GlassPage(
      title: 'Waiting to start',
      plain: true,
      onRefresh: reload,
      children: [
        if (widget.notice case final n?) QuestNotice(text: n),
        QuestHero(
          tile: IconTile(Icons.schedule_rounded, c.green),
          faces: [
            for (final p in shown)
              if (p.user.userId != _api.userId) p.user.username,
          ],
          title: ch.task,
          subtitle:
              '${dateRange(ch.startDate, ch.lastCheck)} · '
              '${scheduleSummary(ch.days, ch.checks)}',
        ),
        QuestNotice(
          text:
              'Starts ${shortDate(ch.startDate)} at midnight in '
              '${zonePlace(tz)}. No checks or charges until then.',
        ),
        if (ch.joinDeadline != null) QuestText(joinBy(ch.joinDeadline!, tz)),
        const GlassHeading('Team · At least 2 needed', large: true),
        QuestCard([
          for (final p in shown)
            personRow(
              p.user,
              me: p.user.userId == _api.userId,
              subtitle: p.status == 'joined' ? 'Joined' : 'Pending',
            ),
        ]),
        if (ch.me.status == 'invited')
          primaryButton(
            'Join challenge',
            () => Navigator.of(context)
                .push(
                  MaterialPageRoute(
                    builder: (_) => JoinView(challengeId: ch.id),
                  ),
                )
                .then((_) => reload()),
          ),
        if (host && ch.openToLink)
          secondaryButton('Share invite link', () async {
            final circle = await _api.circles.get(_api.userId, ch.circleId);
            if (!context.mounted || circle is! Ok) return;
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OwnerLinkView(
                  circle: (circle as Ok).value,
                  challengeId: ch.id,
                  task: ch.task,
                ),
              ),
            );
          }),
        if (host)
          textButton(
            'Cancel challenge',
            () => _confirm(context, ch, cancel: true),
          )
        else if (ch.me.joined)
          textButton('Withdraw', () => _confirm(context, ch, cancel: false)),
      ],
    );
  }

  Future<void> _confirm(
    BuildContext context,
    ChallengeRes ch, {
    required bool cancel,
  }) async {
    final label = cancel ? 'Cancel challenge' : 'Withdraw';
    final ok = await showGlassSheet<bool>(
      context,
      (ctx) => QuestSheet(
        title: cancel ? 'Cancel challenge?' : 'Withdraw from this challenge?',
        children: [
          const QuestText(
            'No checks or charges. Your slot opens now. You stay in the '
            'circle.',
          ),
          DangerButton(label, () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final res = cancel
        ? await _api.challenges.cancel(_api.userId, ch.id)
        : await _api.challenges.withdraw(_api.userId, ch.id);
    if (!context.mounted) return;
    if (res case Err(:final problem)) {
      showGlassToast(context, problem.displayMessage);
      return;
    }
    Navigator.of(context).pop('No charges. Your challenge slot is free.');
  }
}

/// \"We needed 2 people\": fewer than 2 joined by the deadline.
class CancelledView extends StatelessWidget {
  final String task;
  const CancelledView({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    final noun = plural(taskNoun(task), 2);
    return GlassPage(
      title: 'Invitation',
      plain: true,
      children: [
        MascotCard(
          title: 'We needed 2 people',
          body: 'No $noun started. No charges. Your slot is free.',
          actions: [
            primaryButton(
              'Back to Friends',
              () => Navigator.of(context).popUntil((r) => r.isFirst),
            ),
          ],
        ),
      ],
    );
  }
}
