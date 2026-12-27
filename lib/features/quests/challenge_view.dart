import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../friends/friends_view.dart';
import 'history_view.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';
import 'results_view.dart';

/// What my own check is doing in the app, on top of zinc's status. Only a
/// saved check counts.
enum CheckState { idle, saving, failed }

/// The headline and line under the team ring, from zinc's day and my own
/// app state. Kept apart from the widget so the states are tested.
({String title, String body}) challengeMessage(
  ChallengeRes ch,
  CheckState check, {
  DateTime? now,
}) {
  final place = zonePlace(ch.me.timezone ?? 'UTC');
  final noun = taskNoun(ch.task);
  final day = ch.day;
  if (check == CheckState.saving) {
    return (
      title: 'Saving your check…',
      body: 'We’ll tell the team once it saves.',
    );
  }
  if (check == CheckState.failed) {
    return (
      title: 'Your $noun didn’t save',
      body: 'Your team hasn’t been notified.',
    );
  }
  final last = ch.waitingDates.isEmpty ? null : ch.waitingDates.first;
  if (ch.me.todayStatus == 'protected' && ch.me.graceLeft == 0) {
    return (
      title: 'Streak held',
      body: 'You used your grace day. The team stays at ${ch.streak.current}.',
    );
  }
  if (day == null) {
    if (ch.streak.current == 0 && ch.streak.best > 0) {
      return (title: 'We start fresh', body: 'Best streak: ${ch.streak.best}.');
    }
    return (title: 'No $noun today', body: 'Rest day for the team.');
  }
  return switch (day.message) {
    'all_done' => (
      title: 'Everyone finished!',
      body: 'We’ll confirm the streak after everyone’s day closes.',
    ),
    'done' => (
      title: 'You’re done',
      body: last == null
          ? 'Your check is saved.'
          : 'Your check is saved. ${weekdayName(last.date)} · Waiting for '
                '${last.waitingFor} ${plural('check', last.waitingFor)}.',
    ),
    _ => (
      title: 'Your $noun is due today',
      body: 'Finish by midnight in $place.',
    ),
  };
}

/// A challenge: the team streak, my next action, each person's status in a
/// stable order (no ranking), nudges, and shared history.
class ChallengeView extends StatefulWidget {
  final String challengeId;
  final String? notice;
  const ChallengeView({super.key, required this.challengeId, this.notice});

  @override
  State<ChallengeView> createState() => _ChallengeViewState();
}

class _ChallengeViewState extends State<ChallengeView> {
  late final QuestApi _api = QuestApi.of(context);
  ChallengeRes? _ch;
  List<HistoryDateRes> _dates = const [];
  Problem? _error;
  CheckState _check = CheckState.idle;
  String? _versionId;
  late String? _notice = widget.notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final history = _api.challenges.history(_api.userId, widget.challengeId);
    final res = await _api.challenges.get(_api.userId, widget.challengeId);
    // The week strip only; the page works without it.
    final dates = switch (await history) {
      Ok(:final value) => value,
      Err() => _dates,
    };
    if (!mounted) return;
    setState(() {
      _dates = dates;
      switch (res) {
        case Ok(:final value):
          _ch = value;
          _error = null;
        case Err(:final problem):
          _error = problem;
      }
    });
  }

  /// The habit version to check in, looked up once from my habit id.
  Future<String?> _version() async {
    if (_versionId != null) return _versionId;
    final habitId = _ch?.me.habitId;
    if (habitId == null) return null;
    final session = context.read<SessionController>();
    final res = await session.habits.byId(_api.userId, habitId);
    if (res case Ok(:final value)) _versionId = value.id;
    return _versionId;
  }

  Future<void> _checkIn() async {
    HapticFeedback.mediumImpact();
    setState(() => _check = CheckState.saving);
    final version = await _version();
    if (!mounted) return;
    final session = context.read<SessionController>();
    final res = version == null
        ? Err<void>(Problem.local('Could not find your habit'))
        : await session.executions.complete(_api.userId, version);
    if (!mounted) return;
    if (res is Err) {
      setState(() => _check = CheckState.failed);
      return;
    }
    await _load();
    if (mounted) setState(() => _check = CheckState.idle);
  }

  Future<void> _undo() async {
    final version = await _version();
    if (!mounted || version == null) return;
    final res = await context.read<SessionController>().executions.undoComplete(
      _api.userId,
      version,
    );
    if (!mounted) return;
    if (res case Err(:final problem)) {
      showGlassToast(context, problem.displayMessage);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final ch = _ch;
    if (ch == null) {
      return GlassPage(
        title: 'Challenge',
        plain: true,
        children: [
          if (_error case final e?)
            GlassBanner(
              icon: Icons.cloud_off_rounded,
              title: e.displayMessage,
              error: true,
              action: GlassTextButton(
                large: true,
                label: 'Retry',
                onPressed: _load,
              ),
            )
          else
            const SizedBox(height: 320, child: AppLoader()),
        ],
      );
    }
    return _page(context, ch);
  }

  Widget _page(BuildContext context, ChallengeRes ch) {
    final t = GlassTokens.of(context);
    final c = QuestColors.of(context);
    final day = ch.day;
    final msg = challengeMessage(ch, _check);
    final mine = ch.me.todayStatus;
    final final_ = mine == 'protected' || mine == 'missed';
    final done = mine == 'done';
    final open = mine == 'open' && ch.me.joined;
    final done$ = day?.done ?? 0, taking = day?.taking ?? ch.joined.length;
    final graceUsed = ch.me.graceLeft == 0;

    Widget action() {
      if (ch.status == 'ended') {
        return secondaryButton(
          'View results',
          () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ResultsView(challengeId: ch.id)),
          ),
        );
      }
      if (final_) return secondaryButton('View history', _history);
      if (_check == CheckState.saving) return primaryButton('Saving…', null);
      if (_check == CheckState.failed) return primaryButton('Retry', _checkIn);
      if (done) return textButton('Undo check-in', _undo);
      if (open) {
        return primaryButton('Check in', _checkIn, icon: Icons.check_rounded);
      }
      return const SizedBox.shrink();
    }

    return GlassPage(
      title: 'Challenge',
      plain: true,
      onRefresh: _load,
      children: [
        if (_notice case final n?) QuestNotice(text: n),
        Row(
          children: [
            Expanded(
              child: Text(
                '${ch.circleName}'
                '${day == null ? '' : ' · ${dayDate(day.date)}'}',
                style: TextStyle(fontSize: 15, color: t.muted),
              ),
            ),
            GlassIconButton(
              icon: ch.me.muted
                  ? Icons.notifications_off_outlined
                  : Icons.more_horiz_rounded,
              label: 'Challenge options',
              onTap: () => _options(context, ch),
            ),
          ],
        ),
        QuestTitle(ch.task),
        _StreakCard(ch: ch, dates: _dates, done: done$, taking: taking),
        QuestHeadline(msg.title),
        QuestText(msg.body),
        action(),
        if (ch.me.muted)
          QuestNotice(
            child: Row(
              children: [
                const Expanded(
                  child: Text('Reminders muted for this challenge.'),
                ),
                GlassTextButton(
                  large: true,
                  label: 'Unmute',
                  onPressed: () => _mute(ch, false),
                ),
              ],
            ),
          ),
        const GlassHeading('Your team', large: true),
        QuestCard([
          for (final m in meFirst(
            day?.members ?? const <TeamMemberRes>[],
            (m) => m.user.userId == _api.userId,
          ))
            _TeamRow(
              member: m,
              me: m.user.userId == _api.userId,
              saving: _check == CheckState.saving,
              graceUsed: graceUsed,
              onNudge: () => _nudge(context, ch, m),
            ),
          if (day == null)
            for (final u in ch.joined)
              personRow(u, me: u.userId == _api.userId),
        ]),
        QuestCard([
          GlassRow(
            leading: IconTile(Icons.calendar_month_rounded, c.green),
            title: 'Team history',
            subtitle: 'All challenge dates',
            large: true,
            chevron: true,
            onTap: _history,
          ),
          GlassRow(
            leading: IconTile(Icons.verified_user_outlined, c.blue),
            title: 'Your grace day',
            subtitle: graceUsed ? 'Used' : '1 left · Protects the team only',
            large: true,
            chevron: true,
            onTap: () => graceUsed
                ? Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GraceUsedView(challengeId: ch.id),
                    ),
                  )
                : showGlassSheet<void>(
                    context,
                    (_) => const QuestSheet(
                      title: '1 grace day left',
                      children: [
                        QuestText(
                          'Your first unfinished day holds the team streak '
                          'automatically. Skips, freezes and vacations count. '
                          'Your own stake can still apply.',
                        ),
                      ],
                    ),
                  ),
          ),
          GlassRow(
            leading: IconTile(Icons.settings_outlined, c.green),
            title: 'Challenge settings',
            subtitle: ch.me.muted ? 'Muted' : 'Reminders on',
            large: true,
            chevron: true,
            onTap: () => _options(context, ch),
          ),
        ]),
      ],
    );
  }

  void _history() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => HistoryView(challengeId: widget.challengeId),
    ),
  );

  Future<void> _mute(ChallengeRes ch, bool muted) async {
    final res = await _api.challenges.mute(_api.userId, ch.id, muted);
    if (!mounted) return;
    if (res case Err(:final problem)) {
      showGlassToast(context, problem.displayMessage);
    }
    await _load();
  }

  Future<void> _options(BuildContext context, ChallengeRes ch) async {
    final c = QuestColors.of(context);
    final pick = await showGlassSheet<String>(
      context,
      (ctx) => QuestSheet(
        title: ch.task,
        children: [
          QuestCard([
            GlassRow(
              leading: IconTile(
                ch.me.muted
                    ? Icons.notifications_none_rounded
                    : Icons.notifications_off_outlined,
                c.green,
              ),
              title: ch.me.muted ? 'Unmute reminders' : 'Mute reminders',
              subtitle: 'Only for this challenge',
              large: true,
              onTap: () => Navigator.pop(ctx, 'mute'),
            ),
            GlassRow(
              leading: IconTile(Icons.logout_rounded, c.red),
              title: 'Leave challenge',
              large: true,
              onTap: () => Navigator.pop(ctx, 'leave'),
            ),
          ]),
        ],
      ),
    );
    if (!context.mounted) return;
    if (pick == 'mute') await _mute(ch, !ch.me.muted);
    if (pick == 'leave' && context.mounted) await _leave(context, ch);
  }

  Future<void> _leave(BuildContext context, ChallengeRes ch) async {
    final noun = taskNoun(ch.task);
    final due = ch.me.todayStatus == 'done'
        ? 'Your check is saved.'
        : 'Today’s $noun is still due.';
    final ok = await showGlassSheet<bool>(
      context,
      (ctx) => QuestSheet(
        title: 'Leave challenge?',
        children: [
          QuestText(ch.task),
          QuestText(
            'You’ll stop sharing now. $due No new checks will start. Your '
            'slot opens when your last check is final.',
          ),
          DangerButton('Leave challenge', () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final res = await _api.challenges.leave(_api.userId, ch.id);
    if (!context.mounted) return;
    if (res case Err(:final problem)) {
      showGlassToast(context, problem.displayMessage);
      return;
    }
    Navigator.of(context).pop('Sharing stopped. No new checks will start.');
  }

  Future<void> _nudge(
    BuildContext context,
    ChallengeRes ch,
    TeamMemberRes m,
  ) async {
    final name = m.user.username;
    final buzz = m.nudgeDelivery == 'push';
    final ok = await showGlassSheet<bool>(
      context,
      (ctx) => QuestSheet(
        title: 'Nudge $name?',
        children: [
          QuestCard([
            GlassRow(
              leading: FriendAvatar(name, size: 39),
              title: nudgeText(ch.task),
              subtitle: ch.task,
              large: true,
            ),
          ]),
          QuestNotice(
            text: buzz
                ? '$name’s phone will buzz.'
                : 'They’ll see it in Inbox. No buzz this time.',
          ),
          QuestText(
            'Only 1 teammate can nudge $name today. A buzz counts toward '
            'their daily limit of 3.',
          ),
          primaryButton('Send nudge', () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final res = await _api.challenges.nudge(_api.userId, ch.id, m.user.userId);
    if (!context.mounted) return;
    setState(() {
      _notice = switch (res) {
        Ok(value: 'push') => '$name’s phone buzzed.',
        Ok() => 'They’ll see it in Inbox.',
        Err(:final problem) when isProblem(problem, 'already_nudged') =>
          'Someone already nudged $name today.',
        Err(:final problem) => problem.displayMessage,
      };
    });
    await _load();
  }
}

/// How a day looks in the week strip under the team streak.
enum WeekMark { plain, finished, held, reset }

/// The Monday-to-Sunday week around the challenge's current date, each day
/// marked from team history. Days outside the history stay plain.
List<({DateTime date, WeekMark mark})> weekMarks(
  DateTime focus,
  List<HistoryDateRes> dates,
) {
  final day = DateTime(focus.year, focus.month, focus.day);
  final monday = day.subtract(Duration(days: day.weekday - 1));
  final result = {
    for (final d in dates)
      DateTime(d.date.year, d.date.month, d.date.day): d.result,
  };
  return [
    for (var i = 0; i < 7; i++)
      (
        date: DateTime(monday.year, monday.month, monday.day + i),
        mark: switch (result[DateTime(
          monday.year,
          monday.month,
          monday.day + i,
        )]) {
          'everyone_finished' => WeekMark.finished,
          'held' => WeekMark.held,
          'reset' => WeekMark.reset,
          _ => WeekMark.plain,
        },
      ),
  ];
}

/// The team streak, best streak, today's ring and the week strip.
class _StreakCard extends StatelessWidget {
  final ChallengeRes ch;
  final List<HistoryDateRes> dates;
  final int done;
  final int taking;
  const _StreakCard({
    required this.ch,
    required this.dates,
    required this.done,
    required this.taking,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final c = QuestColors.of(context);
    final s = ch.streak;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Glass(
        padding: const EdgeInsets.all(17),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    label:
                        'Team streak ${s.current} days. Best ${s.best} days.',
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.local_fire_department_rounded,
                              size: 22,
                              color: c.amber,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Team streak',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: c.amber,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${s.current} ${s.current == 1 ? 'day' : 'days'}',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1,
                          ),
                        ),
                        Text(
                          'Best · ${s.best} ${s.best == 1 ? 'day' : 'days'}',
                          style: TextStyle(fontSize: 15, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                Semantics(
                  label: '$done of $taking done',
                  excludeSemantics: true,
                  child: ProgressRing(
                    value: taking == 0 ? 0 : done / taking,
                    size: 82,
                    stroke: 6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$done / $taking',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'done',
                          style: TextStyle(fontSize: 13, color: t.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            _WeekStrip(
              ch: ch,
              dates: dates,
              allDone: done > 0 && done == taking,
            ),
          ],
        ),
      ),
    );
  }
}

/// Mon to Sun: ticks for finished days, a shield for held, a cross for a
/// reset, and today filled green.
class _WeekStrip extends StatelessWidget {
  final ChallengeRes ch;
  final List<HistoryDateRes> dates;
  final bool allDone;
  const _WeekStrip({
    required this.ch,
    required this.dates,
    required this.allDone,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final c = QuestColors.of(context);
    final focus =
        ch.day?.date ??
        ch.me.today ??
        (dates.isEmpty ? DateTime.now() : dates.first.date);
    final today = DateTime(focus.year, focus.month, focus.day);
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 13, bottom: 2),
        child: Row(
          children: [
            for (final (i, d) in weekMarks(focus, dates).indexed)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      letters[i],
                      style: TextStyle(fontSize: 15, color: t.muted),
                    ),
                    const SizedBox(height: 5),
                    _dayDot(context, d.date == today, d.mark, d.date.day, t, c),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dayDot(
    BuildContext context,
    bool isToday,
    WeekMark mark,
    int day,
    GlassTokens t,
    QuestColors c,
  ) {
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    final Color bg = isToday
        ? t.accent
        : switch (mark) {
            WeekMark.finished ||
            WeekMark.held => c.green.withValues(alpha: 0.15),
            WeekMark.reset => c.red.withValues(alpha: 0.12),
            WeekMark.plain => t.track,
          };
    final Color fg = isToday
        ? onAccent
        : switch (mark) {
            WeekMark.finished || WeekMark.held => c.green,
            WeekMark.reset => c.red,
            WeekMark.plain => Theme.of(context).colorScheme.onSurface,
          };
    final Widget child = switch (mark) {
      WeekMark.finished => Icon(Icons.check_rounded, size: 17, color: fg),
      WeekMark.held => Icon(Icons.shield_outlined, size: 16, color: fg),
      WeekMark.reset => Text('×', style: TextStyle(fontSize: 16, color: fg)),
      WeekMark.plain when isToday && allDone => Icon(
        Icons.check_rounded,
        size: 16,
        color: fg,
      ),
      WeekMark.plain => Text('$day', style: TextStyle(fontSize: 15, color: fg)),
    };
    return Container(
      width: 31,
      height: 31,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: child,
    );
  }
}

/// One teammate today: Done, Due today, Protected, or Nudge / Nudged.
class _TeamRow extends StatelessWidget {
  final TeamMemberRes member;
  final bool me;
  final bool saving;
  final bool graceUsed;
  final VoidCallback onNudge;
  const _TeamRow({
    required this.member,
    required this.me,
    required this.saving,
    required this.graceUsed,
    required this.onNudge,
  });

  @override
  Widget build(BuildContext context) {
    final c = QuestColors.of(context);
    final s = member.status;
    final Widget end;
    VoidCallback? tap;
    if (s == 'done') {
      end = QuestStatus('Done', color: c.green, icon: Icons.check_rounded);
    } else if (me) {
      end = QuestStatus(switch (s) {
        _ when saving => 'Saving',
        'protected' => graceUsed ? 'Grace used' : 'Protected',
        'missed' => 'Missed',
        'waiting' => 'Not open yet',
        _ => 'Due today',
      });
    } else if (s == 'protected') {
      end = const QuestStatus('Protected');
    } else if (member.nudged) {
      end = const QuestPill('Already nudged');
    } else if (member.canNudge) {
      end = const QuestPill('Nudge', green: true);
      tap = onNudge;
    } else {
      end = QuestStatus(switch (s) {
        'missed' => 'Missed',
        'waiting' => 'Not open yet',
        _ => 'Due today',
      });
    }
    return personRow(member.user, me: me, trailing: end, onTap: tap);
  }
}

/// "Grace day used": only I see why the team held.
class GraceUsedView extends StatelessWidget {
  final String challengeId;
  const GraceUsedView({super.key, required this.challengeId});

  @override
  Widget build(BuildContext context) {
    final c = QuestColors.of(context);
    return GlassPage(
      title: 'Your grace day',
      plain: true,
      children: [
        QuestHero(
          tile: IconTile(Icons.verified_user_outlined, c.green),
          title: 'Grace day used',
          subtitle: 'The team kept its streak. Only you see why.',
        ),
        const QuestText(
          'Each person gets 1 automatic grace day. A skip, freeze or '
          'vacation counts too. Your next unfinished day resets the team '
          'streak.',
        ),
        const QuestNotice(
          text:
              'Your own stake can still apply. A personal freeze protects '
              'only you.',
        ),
        secondaryButton(
          'View team history',
          () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => HistoryView(challengeId: challengeId),
            ),
          ),
        ),
      ],
    );
  }
}

/// Used by Today and Inbox to show a member's name.
String memberName(UserRef u, String me) => u.userId == me ? 'You' : u.username;
