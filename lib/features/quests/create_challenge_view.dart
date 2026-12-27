import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../../data/friend_repository.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import 'circle_view.dart';
import 'habit_settings.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';
import 'slots_view.dart';
import 'waiting_view.dart';

/// Create challenge in 5 steps: Goal, Team, Dates, Your habit, Review. The
/// goal, days and dates lock once invites go out.
class CreateChallengeView extends StatefulWidget {
  final String circleId;
  final String circleName;

  /// Pre-picked people, from \"Add a challenge\" on the invite screen.
  final List<String> team;

  /// Do it again: the finished challenge to copy. Nobody rejoins
  /// automatically.
  final ChallengeRes? again;
  const CreateChallengeView({
    super.key,
    required this.circleId,
    required this.circleName,
    this.team = const [],
    this.again,
  });

  @override
  State<CreateChallengeView> createState() => _CreateChallengeViewState();
}

const _stepNames = ['Goal', 'Team', 'Dates', 'Your habit', 'Review'];
const _weekOptions = [1, 2, 4, 8];

class _CreateChallengeViewState extends State<CreateChallengeView> {
  late final QuestApi _api = QuestApi.of(context);
  late final HabitDraft _draft = newHabitDraft(context);
  late final _goal = TextEditingController(text: widget.again?.task ?? '');
  late List<int> _days = widget.again?.days ?? [1, 3, 5];
  late final Set<String> _team = {...widget.team};
  late int _weeks = widget.again?.weeks ?? 2;
  late DateTime _start = earliestStart(DateTime.now(), _days);
  CircleRes? _circle;

  /// Friends' usernames, for teammates who aren't in the circle yet.
  final _friendNames = <String, String>{};
  int _step = 0;
  bool _busy = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    if (widget.again != null) {
      _notice = 'Fresh invites. Nobody rejoins automatically.';
    }
    // The host takes a slot at once, so a full plan can't start one.
    _api.challenges.slots(_api.userId).then((res) {
      if (!mounted || res is! Ok<SlotsRes> || !res.value.full) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const SlotsView()));
    });
    _api.circles.get(_api.userId, widget.circleId).then((res) {
      if (!mounted || res is! Ok<CircleRes>) return;
      setState(() {
        _circle = res.value;
        // The whole circle is ticked to start with, unless the caller
        // already picked people. Each person still has to accept.
        if (widget.team.isEmpty && _team.isEmpty) {
          _team.addAll([
            for (final m in res.value.members)
              if (m.user.userId != _api.userId) m.user.userId,
          ]);
        }
      });
    });
    _api.friends.friends(_api.userId).then((res) {
      if (!mounted || res is! Ok<List<FriendRes>>) return;
      setState(() {
        for (final f in res.value) {
          _friendNames[f.userId] = f.username;
        }
      });
    });
  }

  @override
  void dispose() {
    _goal.dispose();
    _draft.dispose();
    super.dispose();
  }

  List<DateTime> get _dates => scheduleDates(_start, _weeks, _days);
  String get _task => _goal.text.trim();

  void _setDays(List<int> days) {
    _days = days;
    final earliest = earliestStart(DateTime.now(), _days);
    if (!_days.contains(_start.weekday) || _start.isBefore(earliest)) {
      _start = earliest;
    }
  }

  Future<void> _continue() async {
    setState(() => _notice = null);
    if (_step == 0 && _task.isEmpty) {
      setState(() => _notice = 'Enter a goal first.');
      return;
    }
    if (_step == 1 && _team.isEmpty) {
      setState(() => _notice = 'Choose at least 1 other person.');
      return;
    }
    if (_step < 4) {
      setState(() => _step++);
      return;
    }
    setState(() => _busy = true);
    final res = await _api.challenges.create(
      _api.userId,
      CreateChallengeReq(
        circleId: widget.circleId,
        task: _task,
        days: _days,
        startDate: _start,
        weeks: _weeks,
        teamUserIds: _team.toList(),
        openToLink: _circle?.isOwner ?? false,
        habit: _draft.toReq(),
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (res) {
      case Ok(:final value):
        if (value.me.habitId case final habitId?) {
          await finishHabitSetup(context, _draft, habitId, _task);
        }
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) =>
                WaitingView(challengeId: value.id, notice: 'Invites sent.'),
          ),
        );
      case Err(:final problem)
          when isProblem(problem, 'challenge_start_too_soon'):
        setState(() {
          _start = earliestStart(DateTime.now(), _days);
          _step = 2;
          _notice = 'Pick ${shortDate(_start)} or later to allow 48 hours.';
        });
      case Err(:final problem) when isProblem(problem, 'challenge_slots_full'):
        await Navigator.of(
          context,
        ).pushReplacement(MaterialPageRoute(builder: (_) => const SlotsView()));
      case Err(:final problem):
        setState(() => _notice = problem.displayMessage);
    }
  }

  Future<bool> _back() async {
    if (_step == 0) return true;
    setState(() => _step--);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: GlassPage(
        title: '${_step + 1} of 5 · ${_stepNames[_step]}',
        plain: true,
        actions: [
          GlassTextButton(
            large: true,
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        dock: GlassButton(
          label: _step == 4 ? 'Create and invite' : 'Continue',
          busy: _busy,
          onPressed: _continue,
        ),
        children: [
          QuestSteps(_step),
          if (_notice case final n?) QuestNotice(text: n),
          ...switch (_step) {
            0 => _goalStep(),
            1 => _teamStep(),
            2 => _datesStep(),
            3 => _habitStep(),
            _ => _reviewStep(),
          },
        ],
      ),
    );
  }

  List<Widget> _goalStep() => [
    const QuestTitle('What will you do?'),
    QuestField(
      controller: _goal,
      label: 'Shared goal',
      maxLength: 28,
      onChanged: (_) => setState(() {}),
    ),
    const GlassHeading('Repeat on', large: true),
    QuestSegments(
      labels: [for (var d = 1; d <= 7; d++) shortWeekday(d).substring(0, 2)],
      semantics: [for (var d = 1; d <= 7; d++) shortWeekday(d)],
      selected: (i) => _days.contains(i + 1),
      onTap: (i) => setState(() {
        final d = i + 1;
        if (_days.contains(d)) {
          if (_days.length == 1) {
            _notice = 'Choose at least 1 day.';
            return;
          }
          _setDays([..._days]..remove(d));
        } else {
          _setDays([..._days, d]..sort());
        }
      }),
    ),
    const QuestText(
      '1 check on each selected day. Everyone follows the same schedule.',
    ),
    const QuestNotice(
      text:
          'The team gains 1 day when everyone finishes. Each person has 1 '
          'automatic grace day.',
    ),
  ];

  List<Widget> _teamStep() {
    final circle = _circle;
    final members = [
      for (final m in circle?.members ?? const <CircleMemberRes>[])
        if (m.user.userId != _api.userId) m.user,
    ];
    return [
      const QuestTitle('Choose your team'),
      const QuestText('You’re in. Choose at least 1 more person.'),
      if (circle == null)
        const SizedBox(
          height: 80,
          child: Center(child: CircularProgressIndicator()),
        )
      else if (members.isNotEmpty)
        QuestCard([
          for (final u in members)
            personRow(
              u,
              subtitle: 'Circle member',
              trailing: QuestCheck(_team.contains(u.userId)),
              onTap: () => setState(
                () => _team.contains(u.userId)
                    ? _team.remove(u.userId)
                    : _team.add(u.userId),
              ),
            ),
        ]),
      // Only the owner may include people who haven't joined the circle.
      if (circle?.isOwner ?? false) ...[
        const GlassHeading('Friends not in the circle', large: true),
        FriendPicker(
          picked: _team,
          exclude: {for (final m in circle!.members) m.user.userId},
          onToggle: (id) => setState(
            () => _team.contains(id) ? _team.remove(id) : _team.add(id),
          ),
        ),
      ],
      const QuestText('Only people who accept will get a habit.'),
    ];
  }

  List<Widget> _datesStep() {
    final c = QuestColors.of(context);
    final dates = _dates;
    final earliest = earliestStart(DateTime.now(), _days);
    return [
      const QuestTitle('When do you start?'),
      QuestCard([
        GlassRow(
          leading: IconTile(Icons.calendar_month_rounded, c.green),
          title: 'Start date',
          value: dayDate(_start),
          large: true,
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _start,
              firstDate: earliest,
              lastDate: earliest.add(const Duration(days: 120)),
              selectableDayPredicate: (d) => _days.contains(d.weekday),
            );
            if (picked != null) setState(() => _start = picked);
          },
        ),
      ]),
      QuestText(
        'Today is ${shortDate(DateTime.now())}. Allow at least 48 hours in '
        'every time zone.',
      ),
      const GlassHeading('Length in weeks', large: true),
      QuestSegments(
        labels: [for (final w in _weekOptions) '$w'],
        semantics: [
          for (final w in _weekOptions) '$w ${w == 1 ? 'week' : 'weeks'}',
        ],
        selected: (i) => _weekOptions[i] == _weeks,
        onTap: (i) => setState(() => _weeks = _weekOptions[i]),
      ),
      if (dates.isNotEmpty) ...[
        QuestCard([
          GlassRow(
            leading: IconTile(habitIcon(_task, null), c.green),
            title: dateRange(dates.first, dates.last),
            subtitle: scheduleSummary(_days, dates.length),
            large: true,
          ),
        ]),
        QuestText(
          'First check: ${shortDate(dates.first)}. Last check: '
          '${shortDate(dates.last)}.',
        ),
      ],
    ];
  }

  List<Widget> _habitStep() => [
    const QuestTitle('Make it yours'),
    QuestText('$_task · ${scheduleSummary(_days, _dates.length)}'),
    HabitSettingsSection(draft: _draft),
    const QuestNotice(
      text:
          'Your grace day protects the team. Your personal stake can still '
          'apply.',
    ),
  ];

  List<Widget> _reviewStep() {
    final c = QuestColors.of(context);
    final dates = _dates;
    final names = {
      ..._friendNames,
      for (final m in _circle?.members ?? const <CircleMemberRes>[])
        m.user.userId: m.user.username,
    };
    final team = [for (final id in _team) names[id] ?? 'Friend'];
    // The deadline: the earlier of a week from now and the earliest start
    // (midnight UTC+14), shown in my own time.
    final earliestMidnight = DateTime.utc(
      _start.year,
      _start.month,
      _start.day,
    ).subtract(const Duration(hours: 14));
    final week = DateTime.now().toUtc().add(const Duration(days: 7));
    final deadline = (week.isBefore(earliestMidnight) ? week : earliestMidnight)
        .toLocal();
    return [
      const QuestTitle('Ready to invite?'),
      QuestHero(
        tile: IconTile(habitIcon(_task, null), c.green),
        faces: team,
        title: _task,
        subtitle:
            '${widget.circleName} · '
            '${dates.isEmpty ? '' : dateRange(dates.first, dates.last)} · '
            '${scheduleSummary(_days, dates.length)}',
      ),
      QuestCard([
        GlassRow(
          leading: IconTile(Icons.group_outlined, c.green),
          title: 'You, ${team.join(', ')}',
          subtitle: joinBy(deadline, _draft.timezone),
          large: true,
        ),
        GlassRow(
          leading: IconTile(Icons.schedule_rounded, c.green),
          title: '${_draft.timeText} · ${zonePlace(_draft.timezone)}',
          subtitle: _draft.proof.label,
          large: true,
        ),
        GlassRow(
          leading: IconTile(Icons.favorite_border_rounded, c.amber),
          title: _draft.stakeLabel,
          subtitle: 'Private to you',
          large: true,
        ),
      ]),
      const QuestText(
        'We start if at least 2 people join. The goal, dates and days lock '
        'when you invite.',
      ),
      const QuestNotice(
        text:
            'Everyone must finish to grow the streak. Each person gets 1 '
            'grace day.',
      ),
    ];
  }
}
