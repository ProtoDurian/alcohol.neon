import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../subscription/tier.dart';
import 'create_challenge_view.dart';
import 'habit_settings.dart';
import 'history_view.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';
import 'slots_view.dart';

/// "You walked together on 5 of 6 days. Best streak: 3. 1 grace day used."
String resultsSummary(ResultsRes r, String task) {
  final noun = taskNoun(task);
  final verb = switch (noun) {
    'walk' => 'walked',
    'run' => 'ran',
    'swim' => 'swam',
    'ride' => 'rode',
    'check' => 'checked in',
    _ => '${noun}ed',
  };
  return 'You $verb together on ${r.together} of ${r.scheduledDays} days. '
      'Best streak: ${r.bestStreak}. ${r.graceDaysUsed} grace '
      '${r.graceDaysUsed == 1 ? 'day' : 'days'} used.';
}

/// Results: together days, best streak and grace days, then Done, Keep
/// solo or Do it again. The slot is already free; the circle stays.
class ResultsView extends StatefulWidget {
  final String challengeId;
  const ResultsView({super.key, required this.challengeId});

  @override
  State<ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends State<ResultsView> {
  late final QuestApi _api = QuestApi.of(context);

  Future<Result<(ChallengeRes, ResultsRes)>> _load() async {
    final (ch, r) = await (
      _api.challenges.get(_api.userId, widget.challengeId),
      _api.challenges.results(_api.userId, widget.challengeId),
    ).wait;
    return switch ((ch, r)) {
      (Ok(value: final c), Ok(value: final d)) => Ok((c, d)),
      (Err(:final problem), _) || (_, Err(:final problem)) => Err(problem),
    };
  }

  @override
  Widget build(BuildContext context) => QuestLoad<(ChallengeRes, ResultsRes)>(
    load: _load,
    page: (c) => GlassPage(title: 'Results', plain: true, children: c),
    builder: (context, data, reload) {
      final (ch, r) = data;
      final c = QuestColors.of(context);
      final noun = taskNoun(ch.task);
      return GlassPage(
        title: 'Results',
        plain: true,
        dock: GlassButton(
          label: 'Done',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        children: [
          Image.asset(
            'assets/brand/mascot.png',
            width: 112,
            height: 112,
            excludeFromSemantics: true,
          ),
          // The headline reads the whole summary to screen readers.
          Semantics(
            header: true,
            label: r.endedEarly
                ? 'Ended early. ${resultsSummary(r, ch.task)}'
                : resultsSummary(r, ch.task),
            excludeSemantics: true,
            child: QuestTitle(
              r.endedEarly
                  ? 'Ended early'
                  : '${r.together} of ${r.scheduledDays} together',
              align: TextAlign.center,
            ),
          ),
          QuestText('${ch.circleName} · ${ch.task}', align: TextAlign.center),
          if (!r.finalResults)
            const QuestNotice(
              text: 'Some checks are still closing. These numbers may change.',
            ),
          QuestCard([
            GlassRow(
              leading: IconTile(Icons.local_fire_department_rounded, c.amber),
              title: 'Best streak',
              subtitle:
                  '${r.bestStreak} ${plural('day', r.bestStreak)} together',
              large: true,
            ),
            GlassRow(
              leading: IconTile(Icons.verified_user_outlined, c.blue),
              title:
                  '${r.graceDaysUsed} grace '
                  '${r.graceDaysUsed == 1 ? 'day' : 'days'} used',
              subtitle: r.graceDaysUsed == 0
                  ? 'Nobody needed one.'
                  : 'The team held its streak.',
              large: true,
            ),
            GlassRow(
              leading: IconTile(Icons.calendar_month_rounded, c.green),
              title: 'Shared history',
              subtitle: r.endedEarly
                  ? 'Only dates played count'
                  : 'You finished ${r.mineDone} ${plural(noun, r.mineDone)}',
              large: true,
              chevron: true,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => HistoryView(challengeId: ch.id),
                ),
              ),
            ),
          ]),
          const QuestText(
            'Your challenge slot is free. Your circle stays together.',
          ),
          secondaryButton('Keep solo', () => _keepSolo(context, ch)),
          secondaryButton(
            'Do it again',
            () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => CreateChallengeView(
                  circleId: ch.circleId,
                  circleName: ch.circleName,
                  again: ch,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Future<void> _keepSolo(BuildContext context, ChallengeRes ch) async {
    final slots = await _api.challenges.slots(_api.userId);
    if (!context.mounted) return;
    final full =
        slots is Ok<SlotsRes> &&
        slots.value.personalLimit != null &&
        (slots.value.personalUsed ?? 0) >= slots.value.personalLimit!;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => full
            ? PersonalFullView(slots: slots.value)
            : KeepSoloView(challenge: ch),
      ),
    );
  }
}

/// Keep solo: a personal habit with the same task and days, from the next
/// scheduled date. Proof and stakes are chosen again.
class KeepSoloView extends StatefulWidget {
  final ChallengeRes challenge;
  const KeepSoloView({super.key, required this.challenge});

  @override
  State<KeepSoloView> createState() => _KeepSoloViewState();
}

class _KeepSoloViewState extends State<KeepSoloView> {
  late final QuestApi _api = QuestApi.of(context);
  late final HabitDraft _draft = newHabitDraft(context);
  bool _busy = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  DateTime get _next {
    final now = DateTime.now();
    for (var i = 1; i <= 7; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      if (widget.challenge.days.contains(d.weekday)) return d;
    }
    return DateTime(now.year, now.month, now.day + 1);
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    final res = await _api.challenges.keepSolo(
      _api.userId,
      widget.challenge.id,
      _draft.toReq(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (res) {
      case Ok(:final value):
        showGlassToast(
          context,
          'Your solo habit starts ${shortDate(value ?? _next)}.',
        );
        Navigator.of(context).popUntil((r) => r.isFirst);
      case Err(:final problem) when isTierProblem(problem):
        final slots = await _api.challenges.slots(_api.userId);
        if (!mounted || slots is! Ok<SlotsRes>) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => PersonalFullView(slots: slots.value),
          ),
        );
      case Err(:final problem):
        showGlassToast(context, problem.displayMessage);
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Keep solo',
    plain: true,
    dock: GlassButton(
      label: 'Start personal habit',
      busy: _busy,
      onPressed: _start,
    ),
    children: [
      QuestTitle(widget.challenge.task),
      QuestText(
        'Start a personal habit on ${longDayDate(_next)}. It uses 1 personal '
        'habit slot.',
      ),
      HabitSettingsSection(draft: _draft),
    ],
  );
}

/// "No personal slots left": Manage habits or Done.
class PersonalFullView extends StatelessWidget {
  final SlotsRes slots;
  const PersonalFullView({super.key, required this.slots});

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Keep solo',
    plain: true,
    children: [
      const QuestTitle('No personal slots left'),
      const QuestText(
        'Your results are safe. Make room for a personal habit to keep '
        'walking solo.',
      ),
      SlotCard(slots),
      primaryButton(
        'Manage habits',
        () => Navigator.of(context).popUntil((r) => r.isFirst),
      ),
      textButton('Done', () => Navigator.of(context).maybePop()),
    ],
  );
}
