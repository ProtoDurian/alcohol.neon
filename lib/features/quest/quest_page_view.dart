import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/problem.dart';
import '../../data/execution_repository.dart';
import '../../data/habit_repository.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/history_date_res.dart';
import '../../generated/zinc/models/member_today_res.dart';
import '../../generated/zinc/models/user_ref_res.dart';
import '../../session/session_controller.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';
import '../dashboard/pencil_tick.dart';
import 'invite_sheet.dart';
import 'quest_copy.dart';
import 'quest_glyph.dart';
import 'quest_scaffold.dart';
import 'quest_settings_view.dart';
import 'quest_style.dart';
import 'wisp_board.dart';

/// A quest, "Today first": the Day N/M bar under the title, then Today, the
/// streak with its grace leaves, and the month. Before a friend joins, Wisp
/// holds the blackboard; at the end, "We did it together".
class QuestPageView extends StatefulWidget {
  final String id;

  /// For screen previews: show this quest and history without loading.
  final ChallengeRes? preview;
  final List<HistoryDateRes>? previewHistory;

  const QuestPageView({
    super.key,
    required this.id,
    this.preview,
    this.previewHistory,
  });

  @override
  State<QuestPageView> createState() => _QuestPageViewState();
}

class _QuestPageViewState extends State<QuestPageView> {
  ChallengeRes? q;
  List<HistoryDateRes> history = const [];
  Problem? error;
  bool checking = false;
  bool againBusy = false;
  SessionController? session;

  QuestRepository get repo => QuestRepository(session!.auth.makeApiClient());
  String get me => session?.userId ?? '';

  @override
  void initState() {
    super.initState();
    q = widget.preview;
    history = widget.previewHistory ?? const [];
    session = context.read<SessionController?>();
    if (widget.preview == null) load();
  }

  Future<void> load() async {
    if (session == null) return;
    final res = await repo.get(me, widget.id);
    final h = await repo.history(me, widget.id);
    if (!mounted) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          q = value;
          error = null;
        case Err(:final problem):
          error = problem;
      }
      if (h case Ok(:final value)) history = value.dates ?? const [];
    });
  }

  Future<void> checkIn() async {
    final quest = q, habit = quest?.me.habitId;
    if (quest == null || habit == null || checking || session == null) return;
    setState(() => checking = true);
    final api = session!.auth.makeApiClient();
    final version = await HabitRepository(api).byId(me, habit);
    Problem? problem;
    switch (version) {
      case Ok(:final value):
        final done = await ExecutionRepository(api).complete(me, value.id);
        // No open day (it settled meanwhile): the reload below shows it.
        if (done case Err(problem: final p) when !isNoOpenDay(p)) problem = p;
      case Err(problem: final p):
        problem = p;
    }
    if (!mounted) return;
    if (problem == null) HapticFeedback.mediumImpact();
    setState(() => checking = false);
    // Reload first: a failed check in may still have worked.
    await load();
    if (!mounted || problem == null) return;
    if (q?.me.todayStatus == 'done') return;
    showErrorToast(
      context,
      problem,
      screen: 'quest_page',
      doing: 'check in',
      thing: 'quest',
      onRetry: checkIn,
    );
  }

  Future<void> nudge(List<MemberTodayRes> open) async {
    final quest = q;
    if (quest == null || open.isEmpty) return;
    var target = open.first;
    if (open.length > 1) {
      final picked = await showQuestSheet<MemberTodayRes>(
        context,
        title: 'Nudge a friend',
        children: (ctx) => [
          const SizedBox(height: 8),
          for (final (i, m) in open.indexed)
            QuestSetRow(
              divider: i > 0,
              onTap: () => Navigator.of(ctx).pop(m),
              leading: FaceRing(
                FaceRing.letterOf(m.user.username ?? ''),
                size: 36,
              ),
              label: Text(m.user.username ?? ''),
            ),
        ],
      );
      if (picked == null) return;
      target = picked;
    }
    await _sendNudge(quest, target);
  }

  Future<void> _sendNudge(ChallengeRes quest, MemberTodayRes target) async {
    final res = await repo.nudge(me, quest.id, target.user.userId ?? '');
    if (!mounted) return;
    switch (res) {
      case Ok():
        showToast(context, 'Nudged');
      case Err(:final problem):
        showErrorToast(
          context,
          problem,
          screen: 'quest_page',
          failed: 'No nudge sent',
          onRetry: () => _sendNudge(quest, target),
        );
    }
    await load();
  }

  Future<void> goAgain() async {
    final quest = q;
    if (quest == null || againBusy) return;
    setState(() => againBusy = true);
    final res = await repo.goAgain(me, quest.id);
    if (!mounted) return;
    var next = switch (res) {
      Ok(:final value) => value.challengeId,
      Err() => null,
    };
    if (res case Err(:final problem)) {
      // Reload first: it may have worked, and then the quest links the next.
      await load();
      if (!mounted) return;
      next = q?.nextId;
      if (next == null) {
        setState(() => againBusy = false);
        showErrorToast(
          context,
          problem,
          screen: 'quest_page',
          doing: 'start it again',
          thing: 'quest',
          onRetry: goAgain,
        );
        return;
      }
    }
    setState(() => againBusy = false);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => QuestPageView(id: next!)),
    );
  }

  /// Lets [asker] in, or not now. On a failure, reload first: when the
  /// request is gone it worked.
  Future<void> answer(UserRefRes asker, {required bool letIn}) async {
    final quest = q;
    if (quest == null) return;
    final id = asker.userId ?? '';
    final res = letIn
        ? await repo.letIn(me, quest.id, id)
        : await repo.notNow(me, quest.id, id);
    await load();
    if (!mounted) return;
    if (res case Err(:final problem)) {
      final open = q?.requests ?? const [];
      if (!open.any((r) => r.userId == id)) return;
      showErrorToast(
        context,
        problem,
        screen: 'quest_page',
        doing: letIn
            ? 'let ${asker.username ?? 'them'} in'
            : 'answer ${asker.username ?? 'them'}',
        thing: 'quest',
        onRetry: () => answer(asker, letIn: letIn),
      );
    }
  }

  void howItWorks() => showQuestSheet<void>(
    context,
    title: 'How it works',
    children: (ctx) => [
      const SizedBox(height: 6),
      const QuestSetRow(
        leading: SizedBox(width: 26, child: QuestGlyph(QuestGlyphKind.check)),
        label: Text('Everyone, every day'),
      ),
      const QuestSetRow(
        divider: true,
        leading: SizedBox(width: 26, child: QuestGlyph(QuestGlyphKind.leaf)),
        label: Text('A leaf covers a miss'),
      ),
      const QuestSetRow(
        divider: true,
        leading: SizedBox(width: 26, child: QuestGlyph(QuestGlyphKind.group)),
        label: Text('1 leaf each, new on Monday'),
      ),
      const SizedBox(height: 14),
      QuestButton('Got it', onPressed: () => Navigator.of(ctx).pop()),
    ],
  );

  void invite() {
    if (q case final quest?) showInviteSheet(context, quest);
  }

  Future<void> settings() async {
    final quest = q;
    if (quest == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => QuestSettingsView(quest: quest)),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final quest = q;
    if (quest == null) {
      return QuestScaffold(
        title: '',
        children: [
          if (error case final e?)
            ErrorPage(
              problem: e,
              screen: 'quest_page',
              doing: 'open this quest',
              thing: 'quest',
              onRetry: load,
            )
          else ...[
            const SizedBox(height: 160),
            const Center(child: AppLoader()),
          ],
        ],
      );
    }
    return switch (quest.status) {
      'waiting' => _waiting(quest),
      'active' => _active(quest),
      'ended' => _ended(quest),
      // Stopped, or a status this app doesn't know yet: show the quest and
      // offer nothing to do in it.
      final status => QuestScaffold(
        title: quest.name ?? '',
        children: [
          const SizedBox(height: 160),
          Text(
            status == 'cancelled'
                ? 'This quest was stopped.'
                : 'Update LazyTax to see this quest.',
            textAlign: TextAlign.center,
            style: QuestText.body(QuestInk.of(context)),
          ),
        ],
      ),
    };
  }

  Widget _navIcons(ChallengeRes quest, {bool share = true}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Quest settings',
        onPressed: settings,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        icon: const QuestGlyph(QuestGlyphKind.sliders, size: 24),
      ),
      if (share)
        IconButton(
          tooltip: 'Invite',
          onPressed: invite,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: const QuestGlyph(QuestGlyphKind.share, size: 24),
        ),
    ],
  );

  Widget _waiting(ChallengeRes quest) {
    final k = QuestInk.of(context);
    final requests = quest.requests ?? const [];
    return QuestScaffold(
      title: quest.name ?? '',
      action: _navIcons(quest, share: false),
      onRefresh: load,
      dock: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QuestButton(
            'Invite friends',
            icon: Icons.ios_share_rounded,
            onPressed: invite,
          ),
          QuestTextButton('How it works', onPressed: howItWorks),
        ],
      ),
      children: [
        const SizedBox(height: 14),
        const Center(child: WispBoard()),
        const SizedBox(height: 12),
        Text(
          'Starts when a friend joins',
          textAlign: TextAlign.center,
          style: QuestText.body(k),
        ),
        if (quest.me.isHost)
          for (final r in requests) ...[
            const SizedBox(height: 12),
            _RequestCard(
              name: r.username ?? '',
              onLetIn: () => answer(r, letIn: true),
              onNotNow: () => answer(r, letIn: false),
            ),
          ],
      ],
    );
  }

  Widget _active(ChallengeRes quest) {
    final day = quest.dayNumber ?? 1;
    final bar = _DayBar(day: day, length: quest.lengthDays);
    final todayRows = quest.today?.members ?? const [];
    final iDone = quest.me.todayStatus == 'done';
    final tick = _Tick(
      id: quest.id,
      done: iDone,
      busy: checking,
      onTap: iDone ? null : checkIn,
    );
    final open = [
      for (final m in todayRows)
        if (m.canNudge && m.status == 'not_yet' && m.user.userId != me) m,
    ];

    // A friend who just joined: their practice day costs nothing.
    if (quest.me.practice) {
      return QuestScaffold(
        title: quest.name ?? '',
        action: _navIcons(quest),
        onRefresh: load,
        dock: QuestButton(
          'Bring a friend',
          icon: Icons.ios_share_rounded,
          secondary: true,
          onPressed: invite,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: HandText('Welcome, ${_myName(quest)}', size: 34),
          ),
          QuestCard(
            child: Column(
              children: [
                _TaskRow(quest: quest, note: 'Practice day', tick: tick),
                const SizedBox(height: 8),
                QuestRope(history: history, today: quest.me.today),
                const SizedBox(height: 16),
                _Who(rows: todayRows, me: me),
              ],
            ),
          ),
        ],
      );
    }

    if (day == 1 && quest.streak.current == 0) {
      return QuestScaffold(
        title: quest.name ?? '',
        action: _navIcons(quest),
        onRefresh: load,
        dock: QuestButton(
          'Invite more',
          icon: Icons.ios_share_rounded,
          secondary: true,
          onPressed: invite,
        ),
        children: [
          bar,
          const Padding(
            padding: EdgeInsets.fromLTRB(0, 26, 0, 18),
            child: HandText('Day 1!', size: 44, align: TextAlign.center),
          ),
          QuestCard(
            child: Column(
              children: [
                _TaskRow(quest: quest, tick: tick),
                const SizedBox(height: 16),
                _Who(rows: todayRows, me: me, onAdd: invite),
              ],
            ),
          ),
        ],
      );
    }

    final t = quest.today;
    return QuestScaffold(
      title: quest.name ?? '',
      action: _navIcons(quest),
      onRefresh: load,
      children: [
        bar,
        QuestCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Today',
                      style: QuestText.heading(QuestInk.of(context)),
                    ),
                  ),
                  if (t != null)
                    Semantics(
                      label: '${t.done} of ${t.taking} done',
                      child: ExcludeSemantics(
                        child: HandText(
                          QuestCopy.doneOf(t.done, t.taking),
                          size: 28,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              todayRows.length > 5
                  ? _FaceGrid(rows: todayRows, me: me)
                  : _Who(rows: todayRows, me: me),
              const SizedBox(height: 16),
              if (!iDone)
                QuestButton(
                  'Check in',
                  busy: checking,
                  onPressed: quest.me.habitId == null ? null : checkIn,
                )
              else if (open.isNotEmpty)
                QuestButton(
                  QuestCopy.nudge([
                    for (final m in open) m.user.username ?? '',
                  ]),
                  secondary: true,
                  onPressed: () => nudge(open),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        QuestCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: InARow(quest.streak.current)),
                  if (quest.allowGrace)
                    _Leaves(
                      left: quest.grace.left,
                      total: quest.grace.total,
                      onTap: howItWorks,
                    ),
                ],
              ),
              if (quest.streak.best > quest.streak.current)
                Text(
                  QuestCopy.best(quest.streak.best),
                  style: QuestText.body(QuestInk.of(context)),
                ),
              const SizedBox(height: 6),
              QuestRope(history: history, today: quest.me.today),
            ],
          ),
        ),
        const SizedBox(height: 12),
        QuestCard(
          child: _Month(history: history, today: quest.me.today),
        ),
      ],
    );
  }

  Widget _ended(ChallengeRes quest) {
    final faces = [
      for (final m in quest.members ?? const [])
        Face(m.user.username ?? '', FaceState.done),
    ];
    return QuestScaffold(
      title: quest.name ?? '',
      dock: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QuestButton('Go again', busy: againBusy, onPressed: goAgain),
          const SizedBox(height: 12),
          QuestButton(
            'Share',
            icon: Icons.ios_share_rounded,
            secondary: true,
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'We did it together: ${QuestCopy.inARow(quest.streak.current)}',
              ),
            ),
          ),
          QuestTextButton(
            'Finish',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
      children: [
        const Center(
          child: WispBoard(message: 'We did it\ntogether', width: 184),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: HandText(
            QuestCopy.inARow(quest.streak.current),
            size: 44,
            align: TextAlign.center,
          ),
        ),
        Center(child: FaceRow(faces)),
      ],
    );
  }

  String _myName(ChallengeRes quest) =>
      quest.members
          ?.where((m) => m.user.userId == me)
          .map((m) => m.user.username)
          .firstOrNull ??
      '';
}

/// The thin Day N/M bar under the title.
class _DayBar extends StatelessWidget {
  final int day, length;
  const _DayBar({required this.day, required this.length});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      label: 'Day $day of $length',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 6, 14),
          child: Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (day / length).clamp(0, 1),
                    minHeight: 8,
                    color: k.acc,
                    backgroundColor: k.track,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                QuestCopy.dayOf(day, length),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: k.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The quest's picture, task and the pencil tick.
class _TaskRow extends StatelessWidget {
  final ChallengeRes quest;
  final String? note;
  final Widget tick;
  const _TaskRow({required this.quest, required this.tick, this.note});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Row(
      children: [
        QuestCover(cover: quest.cover, habit: quest.habit),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(quest.task ?? quest.name ?? '', style: QuestText.heading(k)),
              if (note != null) Text(note!, style: QuestText.body(k)),
            ],
          ),
        ),
        tick,
      ],
    );
  }
}

class _Tick extends StatelessWidget {
  final String id;
  final bool done, busy;
  final VoidCallback? onTap;
  const _Tick({
    required this.id,
    required this.done,
    required this.busy,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: done ? 'Done' : 'Check in',
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: busy ? null : onTap,
          child: PencilTick(
            shape: pencilShape(id),
            ink: done ? 1 : null,
            saving: busy,
            press: done ? 1 : 0,
          ),
        ),
      ),
    );
  }
}

/// Faces with names, done first. "You" for me. Tap a face for the name.
class _Who extends StatelessWidget {
  final List<MemberTodayRes> rows;
  final String me;
  final VoidCallback? onAdd;
  const _Who({required this.rows, required this.me, this.onAdd});

  @override
  Widget build(BuildContext context) {
    final sorted = [...rows]
      ..sort(
        (a, b) =>
            (a.status == 'done' ? 0 : 1).compareTo(b.status == 'done' ? 0 : 1),
      );
    return Row(
      children: [
        for (final m in sorted)
          Expanded(
            child: _Person(m: m, me: me, size: 44, named: true),
          ),
        if (onAdd != null)
          Expanded(
            child: Semantics(
              button: true,
              label: 'Add a friend',
              child: ExcludeSemantics(
                child: GestureDetector(
                  onTap: onAdd,
                  child: Column(
                    children: [
                      _AddRing(size: 44),
                      const SizedBox(height: 4),
                      Text('Add', style: _nameStyle(context)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

TextStyle _nameStyle(BuildContext context) => TextStyle(
  fontSize: 14,
  fontWeight: FontWeight.w600,
  height: 1.2,
  color: QuestInk.of(context).ink,
);

class _Person extends StatelessWidget {
  final MemberTodayRes m;
  final String me;
  final double size;
  final bool named;
  const _Person({
    required this.m,
    required this.me,
    required this.size,
    this.named = false,
  });

  @override
  Widget build(BuildContext context) {
    final mine = m.user.userId == me;
    final name = mine ? 'You' : (m.user.username ?? '');
    final state = faceOf(m.status);
    final spoken = switch (state) {
      FaceState.done => '$name, done',
      FaceState.resting => '$name, resting',
      FaceState.open => '$name, not yet',
    };
    return Tooltip(
      message: name,
      triggerMode: TooltipTriggerMode.tap,
      child: Semantics(
        label: spoken,
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FaceRing(
                FaceRing.letterOf(m.user.username ?? '?'),
                state: state,
                size: size,
              ),
              if (named) ...[
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _nameStyle(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AddRing extends StatelessWidget {
  final double size;
  const _AddRing({required this.size});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DashedCircle(k.dash),
        child: Center(
          child: Text(
            '+',
            style: TextStyle(
              fontSize: size * 0.42,
              fontWeight: FontWeight.w700,
              color: k.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedCircle extends CustomPainter {
  final Color color;
  _DashedCircle(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5);
    const n = 24;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(r, i * 2 * 3.14159 / n, 3.14159 / n, false, p);
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}

/// Big groups: faces in a 5-wide grid, no names.
class _FaceGrid extends StatelessWidget {
  final List<MemberTodayRes> rows;
  final String me;
  const _FaceGrid({required this.rows, required this.me});

  @override
  Widget build(BuildContext context) {
    final sorted = [...rows]
      ..sort(
        (a, b) =>
            (a.status == 'done' ? 0 : 1).compareTo(b.status == 'done' ? 0 : 1),
      );
    return GridView.count(
      padding: EdgeInsets.zero,
      crossAxisCount: 5,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 4,
      childAspectRatio: 1.2,
      children: [
        for (final m in sorted)
          Center(
            child: _Person(m: m, me: me, size: 44),
          ),
      ],
    );
  }
}

/// "14 in a row": a big hand number and small words.
class InARow extends StatelessWidget {
  final int n;
  const InARow(this.n, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      label: QuestCopy.inARow(n),
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            HandText('$n', size: 42),
            const SizedBox(width: 3),
            Text('in a row', style: QuestText.body(k)),
          ],
        ),
      ),
    );
  }
}

/// The group's grace leaves: filled ones left, dashed ones used. Big groups
/// show one leaf and the number. Tap for "How it works".
class _Leaves extends StatelessWidget {
  final int left, total;
  final VoidCallback onTap;
  const _Leaves({required this.left, required this.total, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final few = total <= 4;
    return Semantics(
      button: true,
      label: '$left grace days left',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (few)
                  for (var i = 0; i < total; i++)
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: QuestGlyph(
                        i < left
                            ? QuestGlyphKind.leaf
                            : QuestGlyphKind.leafEmpty,
                        size: 22,
                      ),
                    )
                else
                  const QuestGlyph(QuestGlyphKind.leaf, size: 22),
                Padding(
                  padding: const EdgeInsets.only(left: 7),
                  child: Text(
                    QuestCopy.graceLeft(left),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: k.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _Mark { done, leaf, today, open, before }

_Mark _markFor(DateTime d, Map<String, String> results, DateTime today) {
  final key = _iso(d);
  if (d.isAfter(today)) return _Mark.open;
  if (_iso(d) == _iso(today)) return _Mark.today;
  return switch (results[key]) {
    'everyone_finished' => _Mark.done,
    'covered' => _Mark.leaf,
    null => _Mark.before,
    _ => _Mark.open,
  };
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _today(String? today) =>
    DateTime.tryParse(today ?? '') ?? DateUtils.dateOnly(DateTime.now());

Map<String, String> _results(List<HistoryDateRes> h) => {
  for (final d in h)
    if (d.date != null) d.date!: d.result ?? '',
};

/// This week as pinned notes on a rope, Monday first.
class QuestRope extends StatelessWidget {
  final List<HistoryDateRes> history;
  final String? today;
  const QuestRope({super.key, required this.history, required this.today});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final now = _today(today);
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final results = _results(history);
    const turns = [1.5, -1.8, 1.0, -1.2, 2.0, -1.5, 1.2];
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -8,
              right: -8,
              top: 4,
              height: 14,
              child: CustomPaint(painter: _RopeLine(k.dash)),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 13),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 7; i++)
                    _Note(
                      mark: _markFor(
                        monday.add(Duration(days: i)),
                        results,
                        now,
                      ),
                      turn: turns[i],
                    ),
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final l in letters)
                SizedBox(
                  width: 36,
                  child: Text(
                    l,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: k.muted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RopeLine extends CustomPainter {
  final Color color;
  _RopeLine(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(size.width / 2, size.height * 2, size.width, 0);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_RopeLine old) => old.color != color;
}

class _Note extends StatelessWidget {
  final _Mark mark;
  final double turn;
  const _Note({required this.mark, required this.turn});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final fill = switch (mark) {
      _Mark.done => k.pop,
      _Mark.leaf => k.amber,
      _Mark.today => k.glass,
      _ => k.flat,
    };
    final flat = mark == _Mark.open || mark == _Mark.before;
    final spoken = switch (mark) {
      _Mark.done => 'Everyone done',
      _Mark.leaf => 'Grace day',
      _Mark.today => 'Today',
      _ => null,
    };
    Widget note = Container(
      width: 36,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(7),
        boxShadow: flat ? null : k.shadow,
      ),
      foregroundDecoration: mark == _Mark.today
          ? _DashedBox(color: k.acc, radius: 7)
          : null,
      child: switch (mark) {
        _Mark.done => QuestGlyph(QuestGlyphKind.check, color: k.ink),
        _Mark.leaf => const QuestGlyph(QuestGlyphKind.leaf, size: 22),
        _ => null,
      },
    );
    note = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        note,
        Positioned(
          top: -5,
          child: Container(
            width: 6,
            height: 11,
            decoration: BoxDecoration(
              color: k.dash,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ],
    );
    return Semantics(
      label: spoken,
      child: ExcludeSemantics(
        child: Transform.rotate(angle: turn * 3.14159 / 180, child: note),
      ),
    );
  }
}

/// This month: blue for everyone done, amber for a grace day.
class _Month extends StatelessWidget {
  final List<HistoryDateRes> history;
  final String? today;
  const _Month({required this.history, required this.today});

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final now = _today(today);
    final first = DateTime(now.year, now.month);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final last = DateTime(now.year, now.month + 1, 0);
    final end = last.add(Duration(days: 7 - last.weekday));
    final results = _results(history);
    final days = [
      for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1)))
        d,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_months[now.month - 1], style: QuestText.heading(k)),
        const SizedBox(height: 10),
        GridView.count(
          padding: EdgeInsets.zero,
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
          childAspectRatio: 1.1,
          children: [
            for (final l in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Center(
                child: Text(
                  l,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: k.muted,
                  ),
                ),
              ),
            for (final d in days) _Day(d: d, now: now, results: results),
          ],
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  final DateTime d, now;
  final Map<String, String> results;
  const _Day({required this.d, required this.now, required this.results});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final other = d.month != now.month;
    final mark = _markFor(d, results, now);
    final (fill, ink) = switch (mark) {
      _ when other => (Colors.transparent, k.muted),
      _Mark.done => (k.pop, k.ink),
      _Mark.leaf => (k.amber, k.amberInk),
      _Mark.today => (Colors.transparent, k.ink),
      _Mark.open => (k.flat, k.muted),
      _Mark.before => (Colors.transparent, k.muted),
    };
    return Opacity(
      opacity: other || mark == _Mark.before ? 0.45 : 1,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(9),
        ),
        foregroundDecoration: mark == _Mark.today && !other
            ? _DashedBox(color: k.acc, radius: 9)
            : null,
        child: Text(
          '${d.day}',
          style: TextStyle(
            fontSize: 14,
            fontWeight: other || mark == _Mark.before
                ? FontWeight.w400
                : FontWeight.w600,
            color: ink,
          ),
        ),
      ),
    );
  }
}

/// The mockup's 2px dashed outline for today, drawn inside the box.
class _DashedBox extends Decoration {
  final Color color;
  final double radius;
  const _DashedBox({required this.color, required this.radius});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedPainter(this);
}

class _DashedPainter extends BoxPainter {
  final _DashedBox box;
  _DashedPainter(this.box);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration config) {
    final size = config.size;
    if (size == null) return;
    final rect = (offset & size).deflate(1);
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(box.radius - 1)),
      );
    final paint = Paint()
      ..color = box.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }
}

/// "Auto let people in" off: the host sees who wants in.
class _RequestCard extends StatelessWidget {
  final String name;
  final VoidCallback onLetIn, onNotNow;
  const _RequestCard({
    required this.name,
    required this.onLetIn,
    required this.onNotNow,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return QuestCard(
      child: Column(
        children: [
          Row(
            children: [
              _AddRing(size: 44),
              const SizedBox(width: 10),
              Expanded(child: Text(name, style: QuestText.heading(k))),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: QuestButton('Let in', onPressed: onLetIn)),
              const SizedBox(width: 10),
              Expanded(
                child: QuestButton(
                  'Not now',
                  secondary: true,
                  onPressed: onNotNow,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
