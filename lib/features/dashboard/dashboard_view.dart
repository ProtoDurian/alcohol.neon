import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../core/launch_timeline.dart';
import '../../core/navigation.dart';
import '../../core/problem.dart';
import '../../generated/zinc/models/habit_overview_habit_res.dart';
import '../../session/session_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/glass.dart';
import '../../theme/habit_colors.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/glass_tab_bar.dart';
import '../../widgets/app_loader.dart';
import '../habit/create_habit_view.dart';
import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../habit/habit_editor_view.dart';
import '../quests/challenge_view.dart';
import '../friends/friends_view.dart';
import '../inbox/inbox_bell.dart';
import '../nfc/nfc_deep_links.dart';
import '../nfc/nfc_service.dart';
import '../nfc/tap_complete_view.dart';
import '../profile/profile_view.dart';
import '../subscription/freeze_policy.dart';
import '../subscription/tier.dart';
import '../subscription/upgrade_sheet.dart';
import '../vacation/vacation_list_view.dart';
import 'buffers_controller.dart';
import 'circle_week.dart';
import 'circle_week_controller.dart';
import 'dashboard_controller.dart';
import 'owed.dart';
import 'today_plan.dart';

/// Opens the habit editor (create when [habitId] is null, else edit) and reloads
/// the dashboard if it reports a change.
Future<void> _openEditor(
  BuildContext context,
  DashboardController c, {
  String? habitId,
  bool enabled = true,
}) async {
  // New habit is a task to finish or cancel, so it opens as a modal; Edit
  // goes deeper into one habit, so it's pushed.
  final changed = habitId == null
      ? await showGlassModal<bool>(context, (_) => const CreateHabitView())
      : await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) =>
                HabitEditorView(habitId: habitId, initialEnabled: enabled),
          ),
        );
  if (changed == true) c.load(quiet: true);
}

void _openHabit(BuildContext context, DashboardController c, TodayItem item) {
  final id = item.habit.id;
  if (id == null) return;
  // A challenge habit's task and days are locked; its page is the challenge.
  if (ChallengeHabits.of(id) case final challengeId?) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ChallengeView(challengeId: challengeId),
          ),
        )
        .then((_) => c.load(quiet: true));
    return;
  }
  _openEditor(context, c, habitId: id, enabled: item.habit.enabled);
}

/// "Lunch crew · 2 of 4 done" under a challenge habit; null for a personal
/// habit or before my circles load.
String? challengeLine(MyCirclesRes? quests, String? habitId) {
  final challengeId = ChallengeHabits.of(habitId);
  if (challengeId == null) return null;
  final found = quests?.challenge(challengeId);
  if (found == null) return null;
  final (circle, ch) = found;
  final today = ch.today;
  return today == null
      ? circle.name
      : '${circle.name} · ${today.done} of ${today.taking} done';
}

/// "1 h 55 m left", counted down from the item's deadline.
String _timeLeft(DateTime? deadline, DateTime now) {
  if (deadline == null) return '';
  final minutes = deadline.difference(now).inMinutes;
  if (minutes <= 0) return 'Ending now';
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m m left';
  return m == 0 ? '$h h left' : '$h h $m m left';
}

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _monthNames = [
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

String _dateCaption(DateTime d) =>
    '${_weekdayNames[d.weekday - 1]}, ${d.day} ${_monthNames[d.month - 1]}';

/// "Mon 23 Nov", the title of a past day.
String _shortDay(DateTime d) =>
    '${_weekdayNames[d.weekday - 1].substring(0, 3)} ${d.day} '
    '${_monthNames[d.month - 1].substring(0, 3)}';

Future<void> _complete(DashboardController c, HabitOverviewHabitRes h) {
  HapticFeedback.mediumImpact();
  return c.complete(h);
}

/// Skips [h] today after the user confirms, saying how many skips are left.
/// With none left, or when zinc refuses for the plan, it offers the upgrade.
Future<void> _skip(
  BuildContext context,
  DashboardController c,
  HabitOverviewHabitRes h,
) async {
  if (c.skipsLeft <= 0) return _skipLimit(context, c);
  final ok = await showGlassConfirm(
    context,
    title: 'Skip ${h.name ?? 'this habit'} today?',
    message: skipConfirmMessage(c.skipsLeft, c.totalSkip),
    confirmLabel: 'Skip today',
    destructive: false,
  );
  if (!ok || !context.mounted) return;
  HapticFeedback.selectionClick();
  await c.skip(h);
  if (!context.mounted) return;
  if (c.actionError case final p? when isTierProblem(p)) {
    c.clearActionError();
    return _skipLimit(context, c);
  }
}

Future<void> _skipLimit(BuildContext context, DashboardController c) {
  final now = DateTime.now();
  final back = DateTime(now.year, now.month + 1);
  return showUpgradeSheet(
    context,
    limit: PlanLimit.skips,
    title: 'No skips left this month',
    message:
        'You have used all ${c.totalSkip} skips this month. '
        'They come back on ${back.day} ${_monthNames[back.month - 1]}.',
  );
}

/// The skip confirmation: "This uses 1 skip. You'll have 2 of 5 left this
/// month." [left] is before this skip.
String skipConfirmMessage(int left, int total) {
  final after = left - 1;
  return after <= 0
      ? 'This uses your last skip this month.'
      : 'This uses 1 skip. You’ll have $after of $total left this month.';
}

/// Scan tag on an NFC habit; any other habit checks in (a Strava habit can
/// still be checked in by hand). NFC habits also offer Check in by hand.
Future<void> _check(
  BuildContext context,
  DashboardController c,
  HabitOverviewHabitRes h,
) async {
  if (h.proof != 'nfc') return _complete(c, h);
  HapticFeedback.mediumImpact();
  final res = await NfcService().scan(base: AppConfig.current.nfcTagBaseUrl);
  if (!context.mounted) return;
  switch (res) {
    case Ok(value: NfcScanResult(kind: NfcTagKind.lazytax, :final tagId?)):
      // Today reloads when the tap screen closes (didPopNext).
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => TapCompleteView(tagId: tagId)));
    case Ok():
      showGlassToast(
        context,
        'That isn’t a LazyTax tag. Scan the tag for ${h.name ?? 'this habit'}.',
      );
    case Err(:final problem):
      showGlassToast(
        context,
        '${problem.displayMessage} You can still tap Check in.',
      );
  }
}

/// A row's second line: the time (a clock for a habit time, a bell for a
/// reminder time) or Anytime, then the proof and the stake.
Widget _meta(
  BuildContext context,
  HabitOverviewHabitRes h, {
  TextStyle? style,
}) {
  final t = GlassTokens.of(context);
  final base = (style ?? Theme.of(context).textTheme.bodySmall)?.copyWith(
    color: t.muted,
  );
  final time = sortTimeLabel(h);
  final reminderOnly = time != null && parseClockMinutes(h.habitTime) == null;
  return Text.rich(
    TextSpan(
      style: base,
      children: [
        if (time != null) ...[
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
              reminderOnly
                  ? Icons.notifications_none_rounded
                  : Icons.schedule_rounded,
              size: (base?.fontSize ?? 12) + 2,
              color: t.muted,
            ),
          ),
          TextSpan(text: ' $time'),
        ] else
          const TextSpan(text: 'Anytime'),
        for (final part in [?proofLabel(h), ?stakeShort(h)])
          TextSpan(text: ' · $part'),
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

/// Home: the Today, Friends and Me tabs. Today is the daily loop, today's
/// habits with complete/skip, from `GET /Habit/{userId}/overview`.
class DashboardView extends StatelessWidget {
  const DashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (ctx) =>
              // Quiet: a saved Today stays on screen while the fresh one loads.
              DashboardController(ctx.read<SessionController>())
                ..load(quiet: true),
        ),
        // Freezes and vacation for the safety nets — a light, separate fetch
        // so the daily-loop controller stays clean.
        ChangeNotifierProvider(
          create: (ctx) =>
              BuffersController(ctx.read<SessionController>())..load(),
        ),
        // Your circle and the perfect week; reload with each overview.
        ChangeNotifierProvider(
          create: (ctx) {
            final session = ctx.read<SessionController>();
            return CircleWeekController(
              session.auth.makeApiClient(),
              session.userId,
              ctx.read<DashboardController>(),
            );
          },
        ),
      ],
      child: const _DashboardScaffold(),
    );
  }
}

class _DashboardScaffold extends StatefulWidget {
  const _DashboardScaffold();

  @override
  State<_DashboardScaffold> createState() => _DashboardScaffoldState();
}

class _DashboardScaffoldState extends State<_DashboardScaffold>
    with WidgetsBindingObserver, RouteAware {
  late final SessionController _session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A timezone sync can settle days that already ended in the new timezone;
    // tell the user once. Bootstrap syncs before this screen exists, so also
    // check after the first frame.
    _session = context.read<SessionController>()
      ..addListener(_showTimezoneNotice)
      ..addListener(_reloadOnTimezoneChange);
    _timezone = _session.config?.timezone;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showTimezoneNotice());
    // A widget's Scan tag opens the app; scan once Today has the habit.
    _links = context.read<NfcDeepLinkService?>()?..addListener(_scanFromWidget);
    _dashboard = context.read<DashboardController>()
      ..addListener(_scanFromWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scanFromWidget());
  }

  NfcDeepLinkService? _links;
  late final DashboardController _dashboard;

  void _scanFromWidget() {
    final links = _links;
    final v = links?.pendingScan;
    if (!mounted || links == null || v == null) return;
    if (_dashboard.overview == null) return; // wait for Today
    links.consumeScan();
    final item = _dashboard.plan.todo
        .where((i) => i.habit.version.id == v)
        .firstOrNull;
    if (item == null) {
      showGlassToast(context, 'That habit isn’t open today.');
      return;
    }
    _check(context, _dashboard, item.habit);
  }

  String? _timezone;

  int _tab = 0;

  // Friends and Me are built on first visit, so launch loads only Today.
  final _seen = {0};

  void _selectTab(int tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _seen.add(tab);
    });
    // Back on Today: pick up what changed in the other tabs.
    if (tab == 0) didPopNext();
  }

  /// Today may come from the saved overview before bootstrap has the fresh
  /// configuration; if that moved the timezone, Today's checks moved too.
  void _reloadOnTimezoneChange() {
    final tz = _session.config?.timezone;
    if (tz == _timezone) return;
    final had = _timezone != null;
    _timezone = tz;
    if (had && tz != null && mounted) {
      context.read<DashboardController>().load(quiet: true);
    }
  }

  void _showTimezoneNotice() {
    if (!mounted) return;
    final notice = _session.takeTimezoneNotice();
    if (notice == null) return;
    showGlassToast(context, notice, duration: const Duration(seconds: 8));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) routeObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    // Includes a warm NFC link: no app-resume event is required on return.
    // Quiet: Today stays on screen while it refreshes (a loud load swapped
    // it for the full-screen loader after every screen, sheet or dialog).
    if (!mounted) return;
    context.read<DashboardController>().load(quiet: true);
    context.read<BuffersController>().load();
  }

  @override
  void dispose() {
    _session
      ..removeListener(_showTimezoneNotice)
      ..removeListener(_reloadOnTimezoneChange);
    _links?.removeListener(_scanFromWidget);
    _dashboard.removeListener(_scanFromWidget);
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning to the foreground: refetch so completions made on the home-screen
    // widget (which the app isn't notified of) get tallied here too.
    if (state == AppLifecycleState.resumed && mounted) {
      _onResumed();
    }
  }

  /// Follow the phone first (the user may have travelled while away), so the
  /// reload — which also re-plans reminders, dropping today's for habits
  /// completed meanwhile (e.g. on the home-screen widget) — sees the new
  /// timezone.
  Future<void> _onResumed() async {
    final dashboard = context.read<DashboardController>();
    // Idle connections may have died in the background: start a new pool,
    // and open a connection now, while the calls below wait for the token
    // (a Logto refresh when it is over an hour old), so they skip the
    // TCP + TLS handshake.
    final api = context.read<SessionController>().auth.makeApiClient()
      ..resetConnections();
    unawaited(api.warmUp());
    context.read<BuffersController>().load();
    await context.read<SessionController>().syncDeviceTimezone();
    // Quiet: Today stays on screen while it refreshes.
    if (mounted) dashboard.load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<DashboardController>();
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // Each tab scrolls under the frosted tab bar.
        extendBody: true,
        bottomNavigationBar: GlassTabBar(
          index: _tab,
          onTap: _selectTab,
          tabs: [
            const GlassTab(Icons.task_alt_rounded, 'Today'),
            const GlassTab(Icons.group_rounded, 'Friends'),
            // What is owed lives under Me; the dot says there is some.
            GlassTab(
              Icons.person_rounded,
              'Me',
              badge: parseMoney(c.totalDebt) > 0,
              badgeLabel: 'You owe money',
            ),
          ],
        ),
        body: IndexedStack(
          index: _tab,
          children: [
            switch (c.phase) {
              DashboardPhase.loading => const AppLoader(),
              DashboardPhase.error => _ErrorRetry(
                message: c.error?.displayMessage ?? 'Could not load habits',
                onRetry: c.load,
              ),
              DashboardPhase.ready => _Today(c: c),
            },
            if (_seen.contains(1))
              const FriendsView(tab: true)
            else
              const SizedBox.shrink(),
            if (_seen.contains(2))
              const ProfileView(tab: true)
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}

/// The scrolling Today screen: a top block (the title, the streak, the last
/// 7 days and what is left today), the habits still to do, the ones finished
/// today folded under one row, and the safety nets. Rebuilds every 30 s so
/// countdowns stay live.
class _Today extends StatefulWidget {
  final DashboardController c;
  const _Today({required this.c});

  @override
  State<_Today> createState() => _TodayState();
}

class _TodayState extends State<_Today> {
  late final Timer _tick;

  /// A past day picked on the week strip; null for today.
  DateTime? _day;

  /// Whether the rows under "Done today" show.
  bool _showDone = false;
  final _doneKey = GlobalKey();

  /// Opens or closes "Done today". It is often the last thing on screen, so
  /// opening it also scrolls its rows into view.
  void _toggleDone() {
    setState(() => _showDone = !_showDone);
    if (!_showDone) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final header = _doneKey.currentContext;
      if (header == null || !mounted) return;
      final box = header.findRenderObject() as RenderBox;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y < MediaQuery.sizeOf(context).height * 0.4) return;
      Scrollable.ensureVisible(
        header,
        alignment: 0.4,
        duration: GlassMotion.of(context, GlassMotion.slow),
        curve: GlassMotion.curve,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => LaunchTimeline.todayShown(widget.c.fromCache ? 'cache' : 'server'),
    );
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    widget.c.addListener(_watchChecks);
  }

  @override
  void dispose() {
    widget.c.removeListener(_watchChecks);
    _tick.cancel();
    _offerTimer?.cancel();
    _beat?.cancel();
    for (final timer in _linger.values) {
      timer.cancel();
    }
    super.dispose();
  }

  // Habits checked off here a moment ago, by id: each stays in To do while
  // its row celebrates, folds away ([_leaving]), then drops into Done today.
  final _linger = <String, Timer>{};
  final _leaving = <String>{};
  Set<String> _busyBefore = const {};
  Timer? _beat;

  /// A check-in this screen sent that zinc just accepted: the habit was busy
  /// on the last change and is done on this one. Completions that arrive
  /// from elsewhere (Strava, the widget, a tag) pass quietly.
  void _watchChecks() {
    final c = widget.c;
    final plan = c.plan;
    for (final i in plan.items) {
      final id = i.habit.id;
      if (id == null || i.state != TodayState.done) continue;
      if (!_busyBefore.contains(id) || _linger.containsKey(id)) continue;
      _celebrate(id, lastOne: plan.next == null);
    }
    _busyBefore = {
      for (final i in plan.items)
        if (c.isBusy(i.habit)) ?i.habit.id,
    };
  }

  void _celebrate(String id, {required bool lastOne}) {
    HapticFeedback.successNotification();
    if (lastOne) {
      // The day's last habit gets a second, heavier beat.
      _beat?.cancel();
      _beat = Timer(
        const Duration(milliseconds: 220),
        HapticFeedback.heavyImpact,
      );
    }
    _linger[id] = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _leaving.add(id));
      _linger[id] = Timer(const Duration(milliseconds: 260), () {
        if (!mounted) return;
        setState(() {
          _linger.remove(id);
          _leaving.remove(id);
        });
      });
    });
  }

  // Hides the Undo bar 5 seconds after the controller offers it.
  String? _offerSeen;
  Timer? _offerTimer;

  void _watchOffer(String? id) {
    if (id == _offerSeen) return;
    _offerSeen = id;
    _offerTimer?.cancel();
    if (id == null) return;
    _offerTimer = Timer(const Duration(seconds: 5), widget.c.clearUndoOffer);
  }

  void _pickDay(DateTime day, {required bool isToday}) {
    HapticFeedback.selectionClick();
    setState(() => _day = isToday ? null : day);
    if (!isToday) widget.c.loadDay(day);
  }

  /// The block at the top of Today: the title with the streak and inbox, the
  /// last 7 days, then what is left today with friends' faces and a bar. The
  /// lower part opens the day sheet.
  Widget _hero(
    BuildContext context,
    TodayPlan plan,
    CircleWeekController circle,
    DateTime now,
  ) {
    final c = widget.c;
    final day = _day;
    final week = circle.week;
    final next = plan.next;
    final left = plan.todo.length;
    final done = plan.done.length, total = plan.scheduled;
    final win = total > 0 && next == null;
    final when = next == null
        ? ''
        : sortTimeLabel(next.habit) ?? _timeLeft(next.deadline, now);
    final title = total == 0
        ? 'Nothing due today'
        : win
        ? 'All done'
        : '$left to go';
    final subtitle = total == 0
        ? 'Enjoy the rest.'
        : win
        ? 'See you tomorrow.'
        : 'Next: ${next!.habit.name ?? 'Habit'}'
              '${when.isEmpty ? '' : ' · $when'}';
    // zinc keeps a streak per habit, not one for the day: show the longest.
    final streak = c.habits.fold(
      0,
      (best, h) => h.enabled ? math.max(best, h.status.currentStreak) : best,
    );
    return _Hero(
      title: day == null ? 'Today' : _shortDay(day),
      win: day == null && win,
      dim: c.stale,
      streak: streak,
      lit: plan.items.any((i) => i.state == TodayState.done),
      onStreak: () => _openDay(context, DaySection.week),
      strip: c.habits.isEmpty
          ? null
          : _WeekStrip(
              today: c.today,
              selected: day,
              onPick: _pickDay,
              // zinc's week runs Sunday to Saturday; earlier days are
              // unknown here and show no dot.
              perfect: (back) {
                final i = week == null ? -1 : week.today - back;
                return i >= 0 && week!.days[i] == WeekDayState.perfect;
              },
            ),
      child: c.habits.isEmpty
          ? null
          : day != null
          ? _PastNote(c: c, day: day)
          : _HeroDay(
              done: done,
              total: total,
              title: title,
              subtitle: subtitle,
              win: win,
              friends: circle.friends,
              onOpen: (at) => _openDay(context, at),
            ),
    );
  }

  static String? _freezes(BuffersController buffers) {
    final b = buffers.balance;
    return b == null || b.cap <= 0 ? null : '${b.balance} of ${b.cap} freezes';
  }

  /// The day sheet, kept live: a check-in or a friend's progress updates it
  /// while it is open.
  void _openDay(BuildContext context, DaySection at) {
    HapticFeedback.selectionClick();
    final c = widget.c;
    final circle = context.read<CircleWeekController>();
    final buffers = context.read<BuffersController>();
    showGlassSheet<void>(
      context,
      (ctx) => ListenableBuilder(
        listenable: Listenable.merge([c, circle, buffers]),
        builder: (ctx, _) {
          final week = circle.week;
          return DaySheet(
            at: at,
            circle: CircleCard(
              me: myMember(c.plan),
              friends: circle.friends,
              onInvite: () => Navigator.of(
                ctx,
              ).push(MaterialPageRoute(builder: (_) => const FriendsView())),
            ),
            week: week == null
                ? null
                : PerfectWeekCard(
                    days: week.days,
                    today: week.today,
                    earns: week.earns,
                    freezes: _freezes(buffers),
                  ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final buffers = context.watch<BuffersController>();
    final circle = context.watch<CircleWeekController>();
    final plan = c.plan;
    final now = DateTime.now();
    final day = _day;
    final executions = day == null ? null : c.executionsOn(day);
    final items = day == null
        ? plan.items
        : executions == null
        ? const <TodayItem>[]
        : pastItems(c.habits, day, executions);
    // Today splits in two: what is still on the list, and what is finished
    // for the day (a row just checked off lingers on the list a moment).
    final first = <TodayItem>[], later = <TodayItem>[];
    for (final i in items) {
      final finished =
          day == null && i.closed && !_linger.containsKey(i.habit.id);
      (finished ? later : first).add(i);
    }
    final laterLabel = later.every((i) => i.state == TodayState.done)
        ? 'Done today · ${later.length}'
        : 'Finished today · ${later.length}';

    // Banners stay tappable while a saved Today from an earlier day is
    // dimmed below them (Retry must work when today's fails to load).
    final banners = <Widget>[
      if (c.stale)
        const GlassBanner(
          icon: Icons.sync,
          title: 'Updating Today…',
          body: "Showing your last saved list until today's loads.",
        ),
      if (c.refreshError != null)
        GlassBanner(
          icon: Icons.sync_problem,
          title: 'Could not refresh the dashboard',
          body:
              'Saved actions are kept. Totals may be out of date. '
              'Retry refresh — do not submit the action again.',
          action: GlassTextButton(
            label: 'Retry',
            onPressed: () => c.load(quiet: true),
          ),
        ),
      if (c.actionError != null)
        GlassBanner(
          icon: Icons.error_outline,
          title: c.actionError!.displayMessage,
          error: true,
          action: IconButton(
            icon: const Icon(Icons.close),
            onPressed: c.clearActionError,
          ),
        ),
    ];
    // Keyed, so a section that comes or goes (Done today, a banner) leaves
    // the others as they are.
    final sections = <(String, Widget)>[
      for (final (i, banner) in banners.indexed) ('banner-$i', banner),
      if (c.habits.isEmpty)
        ('empty', _EmptyState(onCreate: () => _openEditor(context, c)))
      else ...[
        if (day == null)
          (
            'todo-title',
            _ListHeader(
              title: plan.todo.isNotEmpty
                  ? 'To do'
                  : plan.scheduled == 0
                  ? 'Nothing due today'
                  : 'Nothing left today',
            ),
          ),
        if (first.isNotEmpty)
          (
            'todo',
            _Section(
              items: first,
              c: c,
              now: now,
              readOnly: day != null,
              leaving: _leaving,
            ),
          )
        else if (day != null && executions != null)
          ('empty-day', const _EmptyDay()),
        if (later.isNotEmpty) ...[
          (
            'done-title',
            _DoneHeader(
              key: _doneKey,
              label: laterLabel,
              open: _showDone,
              onTap: _toggleDone,
            ),
          ),
          if (_showDone) ('done', _Section(items: later, c: c, now: now)),
        ],
        ('nets', _SafetyNets(c: c, buffers: buffers)),
      ],
    ];

    final bottom = MediaQuery.paddingOf(context).bottom;
    // New habit: on today's list once there are habits, as the To do link
    // was. The list always keeps room for it, so the last row is never under
    // it.
    final dock = c.habits.isNotEmpty && day == null && !c.stale;
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        // Frosts the status bar once the page scrolls under it.
        SliverPersistentHeader(
          pinned: true,
          delegate: _StatusShade(MediaQuery.paddingOf(context).top),
        ),
        // Pull-to-refresh reloads both the overview and the safety nets.
        CupertinoSliverRefreshControl(
          onRefresh: () => Future.wait([c.load(quiet: true), buffers.load()]),
        ),
        SliverToBoxAdapter(child: _hero(context, plan, circle, now)),
        // One scroll view for every section, so dragging a row to an edge
        // scrolls Today.
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            _NewHabitDock.space + 24 + bottom,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              for (final (i, (key, section)) in sections.indexed)
                _dimWhenStale(
                  ValueKey(key),
                  c.stale && i >= banners.length,
                  section is _Section
                      ? Appear(index: i, sliver: true, child: section)
                      : SliverToBoxAdapter(
                          child: Appear(index: i, child: section),
                        ),
                ),
            ],
          ),
        ),
      ],
    );

    final offerId = day == null ? c.undoOffer : null;
    _watchOffer(c.undoOffer);
    final offer = offerId == null
        ? null
        : c.habits.where((h) => h.id == offerId).firstOrNull;
    return Stack(
      children: [
        Positioned.fill(child: scroll),
        if (dock)
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + bottom,
            child: _NewHabitDock(
              count: c.habits.length,
              buffers: buffers,
              onTap: () => _openEditor(context, c),
            ),
          ),
        // For 5 seconds after a manual check-in, above New habit.
        Positioned(
          left: 16,
          right: 16,
          bottom: 12 + bottom + (dock ? _NewHabitDock.space : 0),
          child: AnimatedSwitcher(
            duration: GlassMotion.of(context, GlassMotion.fast),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.3),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: offer == null
                ? const SizedBox.shrink()
                : _UndoBar(
                    key: ValueKey(offer.id ?? offer.name),
                    name: offer.name ?? 'Habit',
                    onUndo: () => c.undo(offer),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Frosts the status bar once Today scrolls under it. Only this bar and the
/// tab bar use a real backdrop blur.
class _StatusShade extends SliverPersistentHeaderDelegate {
  final double top;
  const _StatusShade(this.top);

  @override
  double get minExtent => top;

  @override
  double get maxExtent => top;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final t = GlassTokens.of(context);
    // Sized here: nothing inside has a height of its own.
    return SizedBox(
      height: top,
      child: AnimatedOpacity(
        // Scrolled at all: the top block is passing under the status bar.
        opacity: shrinkOffset > 0 ? 1 : 0,
        duration: GlassMotion.of(context, GlassMotion.fast),
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: t.strongFill,
                border: Border(
                  bottom: BorderSide(color: t.separator, width: 0.5),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_StatusShade old) => old.top != top;
}

/// Today's top block: the title with the streak and the inbox, then [strip]
/// (the last 7 days) and [child] (what is left today, or a past day's note).
/// A wash of the accent over the glass, edge to edge with round lower
/// corners; it turns brighter once the day is done ([win]).
class _Hero extends StatelessWidget {
  final String title;
  final bool win;

  /// A saved Today from an earlier day: the strip and [child] are dimmed and
  /// not tappable until today's arrives.
  final bool dim;

  /// The longest current streak, in days; 0 hides the pill.
  final int streak;

  /// A habit is done today, so the flame is lit.
  final bool lit;
  final VoidCallback onStreak;
  final Widget? strip;
  final Widget? child;

  const _Hero({
    required this.title,
    required this.win,
    required this.dim,
    required this.streak,
    required this.lit,
    required this.onStreak,
    required this.strip,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final wash = t.accent.withValues(
      alpha: win ? (dark ? 0.30 : 0.24) : (dark ? 0.12 : 0.10),
    );
    final strip = this.strip, child = this.child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The fill runs up past the block's top, so it also sits behind the
        // status bar and the stretch of a pull to refresh.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          top: -1000,
          child: AnimatedContainer(
            duration: GlassMotion.of(context, GlassMotion.slow),
            decoration: BoxDecoration(
              color: Color.alphaBlend(wash, t.fill),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(28),
              ),
              boxShadow: [softShadow(dark)],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 32,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (streak > 0) ...[
                      _StreakPill(days: streak, lit: lit, onTap: onStreak),
                      const SizedBox(width: 10),
                    ],
                    const InboxBell(),
                  ],
                ),
              ),
              if (strip != null || child != null)
                IgnorePointer(
                  ignoring: dim,
                  child: Opacity(
                    opacity: dim ? 0.55 : 1,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (strip != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: strip,
                          ),
                        if (child != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: child,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The streak beside the title: a flame, amber once a habit is done today,
/// and the days. It opens the day sheet at the perfect week.
class _StreakPill extends StatelessWidget {
  final int days;
  final bool lit;
  final VoidCallback onTap;
  const _StreakPill({
    required this.days,
    required this.lit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return Pressable(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: 'Longest streak: $days day${days == 1 ? '' : 's'}',
        excludeSemantics: true,
        child: Glass(
          strong: true,
          soft: true,
          radius: const BorderRadius.all(Radius.circular(18)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 36,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 18,
                  color: lit ? AppColors.streak : t.muted,
                ),
                const SizedBox(width: 4),
                Text(
                  '$days',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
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

/// What is left today, in the top block: "5 to go" over the next habit,
/// friends' faces, and a bar of the day's progress. It opens the day sheet
/// (the faces open it at the circle). Confetti flies once when the day's
/// last habit is done here.
class _HeroDay extends StatefulWidget {
  final int done;
  final int total;
  final String title;
  final String subtitle;
  final bool win;

  /// Null until zinc answers: no faces, and no Invite either.
  final List<CircleMember>? friends;
  final ValueChanged<DaySection> onOpen;

  const _HeroDay({
    required this.done,
    required this.total,
    required this.title,
    required this.subtitle,
    required this.win,
    required this.friends,
    required this.onOpen,
  });

  @override
  State<_HeroDay> createState() => _HeroDayState();
}

class _HeroDayState extends State<_HeroDay>
    with SingleTickerProviderStateMixin {
  // At 1 when idle; runs 0 → 1 once when the day turns done here.
  late final AnimationController _party = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );

  @override
  void didUpdateWidget(_HeroDay old) {
    super.didUpdateWidget(old);
    if (!old.win && widget.win && !MediaQuery.of(context).disableAnimations) {
      _party.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _party.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final w = widget;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The block opens the sheet; the faces inside are their own button,
        // so screen readers reach both.
        Semantics(
          container: true,
          explicitChildNodes: true,
          child: Pressable(
            scale: 0.98,
            onTap: () => w.onOpen(DaySection.top),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 4),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: w.total == 0
                            ? '${w.title}. ${w.subtitle}'
                            : '${w.done} of ${w.total} done. ${w.subtitle}',
                        hint: 'Opens your day',
                        excludeSemantics: true,
                        onTap: () => w.onOpen(DaySection.top),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 28,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              w.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: t.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    CircleFaces(
                      friends: w.friends,
                      onTap: () => w.onOpen(DaySection.circle),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ExcludeSemantics(
                  child: _DayBar(w.total == 0 ? 0 : w.done / w.total),
                ),
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _party,
              builder: (_, _) => _party.value >= 1
                  ? const SizedBox.shrink()
                  : CustomPaint(painter: _ConfettiPainter(_party.value)),
            ),
          ),
        ),
      ],
    );
  }
}

/// The day's progress as a bar that fills in the accent.
class _DayBar extends StatelessWidget {
  final double value;
  const _DayBar(this.value);

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    const round = BorderRadius.all(Radius.circular(5));
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: GlassMotion.of(context, GlassMotion.slow),
      curve: GlassMotion.curve,
      builder: (context, v, _) => SizedBox(
        height: 10,
        child: DecoratedBox(
          decoration: BoxDecoration(color: t.track, borderRadius: round),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(color: t.accent, borderRadius: round),
            ),
          ),
        ),
      ),
    );
  }
}

/// 28 paper pieces thrown up from the middle of the bar, in the habit
/// colors: they rise, spread, fall and fade.
class _ConfettiPainter extends CustomPainter {
  final double t;
  const _ConfettiPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height - 5);
    final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
    for (var k = 0; k < 28; k++) {
      // The same throw for a piece on every frame.
      final random = math.Random(k);
      final angle = -math.pi / 2 + (random.nextDouble() - 0.5) * 2.4;
      final speed = 150 + random.nextDouble() * 170;
      final rise = Curves.easeOut.transform(t) * speed;
      final at =
          origin +
          Offset(math.cos(angle) * rise, math.sin(angle) * rise + 150 * t * t);
      final paint = Paint()
        ..color = habitPalette[k % habitPalette.length].withValues(alpha: fade);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(random.nextDouble() * math.pi + t * (4 + k % 5))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: 8, height: 4.5),
            const Radius.circular(1.5),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// A title above a part of Today's list, with an action at its right end.
class _ListHeader extends StatelessWidget {
  final String title;
  const _ListHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: t.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Done today · 3": one row that shows or hides the habits finished today.
class _DoneHeader extends StatelessWidget {
  final String label;
  final bool open;
  final VoidCallback onTap;
  const _DoneHeader({
    super.key,
    required this.label,
    required this.open,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        container: true,
        button: true,
        label: label,
        hint: open ? 'Hides these habits' : 'Shows these habits',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.98,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: t.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: GlassMotion.of(context, GlassMotion.fast),
                  child: Icon(Icons.expand_more_rounded, color: t.muted),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Above a past day's list: it is read only, and loading or failing.
class _PastNote extends StatelessWidget {
  final DashboardController c;
  final DateTime day;
  const _PastNote({required this.c, required this.day});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final error = c.pastError(day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'A past day. You can look, not change.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: t.muted),
                ),
              ),
              if (c.pastLoading(day))
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: t.muted,
                  ),
                ),
            ],
          ),
        ),
        if (error != null)
          GlassBanner(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load this day',
            body: error.displayMessage,
            error: true,
            action: GlassTextButton(
              label: 'Retry',
              onPressed: () => c.loadDay(day),
            ),
          ),
      ],
    );
  }
}

/// Today's shared column: the summary card, the picker and every row use the
/// same width, corners, inside padding and gap.
const _radius = BorderRadius.all(Radius.circular(20));
const _pad = 14.0;
const _gap = 10.0;

/// A floating glass card with the soft depth: a wide, faint shadow and a
/// light top edge.
class _Card extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Card({required this.child, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.fill,
        borderRadius: _radius,
        border: Border.all(color: t.edge, width: 0.5),
        boxShadow: [softShadow(dark)],
      ),
      position: DecorationPosition.background,
      child: ClipRRect(
        borderRadius: _radius,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: softSheen(dark, _radius),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// The 36 px disc at a card's left edge: the habit's icon in its color.
/// [icon] replaces it for a day that went another way (missed, skipped).
class _HabitIcon extends StatelessWidget {
  final HabitOverviewHabitRes habit;
  final IconData? icon;
  const _HabitIcon({required this.habit, this.icon});

  @override
  Widget build(BuildContext context) {
    final color = habitColor(habit.id);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.22),
      ),
      child: Icon(
        icon ?? habitIcon(habit.name, habit.proof),
        size: 18,
        color: color,
      ),
    );
  }
}

/// A past day with nothing on it.
class _EmptyDay extends StatelessWidget {
  const _EmptyDay();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _gap),
      child: _Card(
        padding: const EdgeInsets.symmetric(horizontal: _pad, vertical: 18),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            'Nothing was due this day.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: GlassTokens.of(context).muted,
            ),
          ),
        ),
      ),
    );
  }
}

/// The day's habits, each its own floating card, as a sliver of Today's
/// scroll view. Long-press a card and drag it to reorder habits planned for
/// the same time (when zinc keeps an order); a drop saves the new order.
class _Section extends StatefulWidget {
  final List<TodayItem> items;
  final DashboardController c;
  final DateTime now;

  /// A past day: no actions and no dragging.
  final bool readOnly;

  /// Habit ids whose rows are folding away, on their way to Done today.
  final Set<String> leaving;
  const _Section({
    required this.items,
    required this.c,
    required this.now,
    this.readOnly = false,
    this.leaving = const {},
  });

  @override
  State<_Section> createState() => _SectionState();
}

class _SectionState extends State<_Section> {
  // The rows as they were when a drag started: a load landing mid-drag must
  // not move rows under the finger (or end the drag). It applies on drop.
  List<TodayItem>? _frozen;
  List<TodayItem> get _items => _frozen ?? widget.items;

  // For the tick as the lifted row passes another row.
  final _rowKeys = <String, GlobalKey>{};
  List<double> _centers = const [];
  int _dragIndex = 0, _slot = 0;
  double _downY = 0;

  String _id(TodayItem i) => i.habit.id ?? i.habit.name ?? '';

  /// The rows the row at [index] may move among, as [start, end): the rows
  /// next to it with the same sort time. Time decides the rest of the order.
  (int, int) _group(int index) {
    final time = sortTimeOf(_items[index].habit);
    var start = index, end = index + 1;
    while (start > 0 && sortTimeOf(_items[start - 1].habit) == time) {
      start--;
    }
    while (end < _items.length && sortTimeOf(_items[end].habit) == time) {
      end++;
    }
    return (start, end);
  }

  bool _canMove(int index) {
    if (widget.readOnly || !widget.c.canReorder) return false;
    final (start, end) = _group(index);
    return end - start > 1;
  }

  void _move(int from, int to) {
    final (start, end) = _group(from);
    // A drop past the group's edge lands at the nearest allowed place.
    final target = to.clamp(start, end - 1);
    final ids = [for (final i in _items.sublist(start, end)) _id(i)];
    ids.insert(target - start, ids.removeAt(from - start));
    setState(() => _frozen = null);
    // Only this group's habits trade places; the rest keep theirs.
    if (target != from) widget.c.reorder(ids);
  }

  void _onStart(int index) {
    HapticFeedback.mediumImpact();
    _dragIndex = _slot = index;
    setState(() => _frozen = widget.items);
    _centers = [
      for (final i in _items)
        switch (_rowKeys[_id(i)]?.currentContext?.findRenderObject()) {
          final RenderBox box when box.hasSize =>
            box.localToGlobal(box.size.center(Offset.zero)).dy,
          _ => double.nan,
        },
    ];
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_frozen == null || _dragIndex >= _centers.length) return;
    final y = _centers[_dragIndex] + e.position.dy - _downY;
    var slot = 0;
    for (var i = 0; i < _centers.length; i++) {
      if (i != _dragIndex && _centers[i] < y) slot++;
    }
    if (slot != _slot) {
      _slot = slot;
      HapticFeedback.selectionClick();
    }
  }

  Widget _row(int index, {bool lifted = false}) {
    final item = _items[index];
    final id = _id(item);
    if (lifted) {
      return _HabitRow(
        item: item,
        c: widget.c,
        now: widget.now,
        readOnly: widget.readOnly,
      );
    }
    final movable = _canMove(index);
    final (start, end) = _group(index);
    final leaving = widget.leaving.contains(id);
    final fast = GlassMotion.of(context, GlassMotion.fast);
    final row = _HabitRow(
      item: item,
      c: widget.c,
      now: widget.now,
      readOnly: widget.readOnly,
      moves: {
        if (movable && index > start)
          const CustomSemanticsAction(label: 'Move up'): () =>
              _move(index, index - 1),
        if (movable && index < end - 1)
          const CustomSemanticsAction(label: 'Move down'): () =>
              _move(index, index + 1),
      },
    );
    return Listener(
      key: ValueKey(id),
      onPointerDown: (e) => _downY = e.position.dy,
      onPointerMove: _onPointerMove,
      // A drag the system cancels drops no row, so nothing calls onReorder.
      onPointerCancel: (_) {
        if (_frozen != null) setState(() => _frozen = null);
      },
      // Clipped only while it folds, so a resting card keeps its shadow.
      child: ClipRect(
        clipBehavior: leaving ? Clip.hardEdge : Clip.none,
        child: AnimatedAlign(
          alignment: Alignment.topCenter,
          heightFactor: leaving ? 0 : 1,
          duration: fast,
          curve: Curves.easeInOut,
          child: AnimatedOpacity(
            opacity: leaving ? 0 : 1,
            duration: fast,
            child: Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: ReorderableDelayedDragStartListener(
                index: index,
                enabled: movable,
                child: KeyedSubtree(
                  key: _rowKeys.putIfAbsent(id, GlobalKey.new),
                  child: row,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The lifted card: raised a little more, with a slight scale-up (none
  /// under Reduce Motion).
  Widget _lifted(Widget _, int index, Animation<double> a) {
    final still = MediaQuery.of(context).disableAnimations;
    return AnimatedBuilder(
      animation: a,
      builder: (context, child) {
        final t = Curves.easeOut.transform(a.value);
        return Transform.scale(scale: still ? 1 : 1 + 0.03 * t, child: child);
      },
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.only(top: _gap),
          child: _row(index, lifted: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    _rowKeys.removeWhere((id, _) => !items.any((i) => _id(i) == id));
    return SliverReorderableList(
      itemCount: items.length,
      itemBuilder: (_, i) => _row(i),
      proxyDecorator: _lifted,
      onReorderStart: _onStart,
      onReorderEnd: (_) => HapticFeedback.lightImpact(),
      onReorderItem: _move,
    );
  }
}

/// Asks before taking back a manual check-in, then takes it back.
Future<void> _askUndo(
  BuildContext context,
  DashboardController c,
  HabitOverviewHabitRes h,
) async {
  final ok = await showGlassConfirm(
    context,
    title: 'Mark “${h.name ?? 'this habit'}” as not done?',
    message: 'You can do this until the day settles at 00:30.',
    confirmLabel: 'Mark as not done',
    cancelLabel: 'Keep it done',
  );
  if (ok) await c.undo(h);
}

/// One habit as a floating card: its icon, name and time · proof · stake,
/// its streak, then the round check button while it's open, a green check
/// once done, or a chip with how the day went. Swipe an open
/// habit left to skip it. Completing it plays a short celebration.
class _HabitRow extends StatefulWidget {
  final TodayItem item;
  final DashboardController c;
  final DateTime now;
  final bool readOnly;

  /// The list's Move up and Move down, merged with the row's own Skip today
  /// so a screen reader offers all of them.
  final Map<CustomSemanticsAction, VoidCallback> moves;
  const _HabitRow({
    required this.item,
    required this.c,
    required this.now,
    this.readOnly = false,
    this.moves = const {},
  });

  @override
  State<_HabitRow> createState() => _HabitRowState();
}

class _HabitRowState extends State<_HabitRow>
    with SingleTickerProviderStateMixin {
  // At 1 when idle; runs 0 → 1 once when the habit turns done here.
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );

  @override
  void didUpdateWidget(_HabitRow old) {
    super.didUpdateWidget(old);
    final same = old.item.habit.id == widget.item.habit.id;
    if (same &&
        !widget.readOnly &&
        old.item.open &&
        widget.item.state == TodayState.done &&
        !MediaQuery.of(context).disableAnimations) {
      _burst.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final item = widget.item, c = widget.c, readOnly = widget.readOnly;
    final h = item.habit;
    final color = habitColor(h.id);
    final open = item.open && !readOnly;
    // An NFC habit offers Scan tag and a manual Check in under its row.
    final nfcOpen = open && h.proof == 'nfc';
    final done = item.state == TodayState.done;
    final busy = c.isBusy(h);
    final IconData? icon = switch (item.state) {
      TodayState.settled => Icons.close_rounded,
      TodayState.skipped => Icons.fast_forward_rounded,
      TodayState.frozen => Icons.ac_unit_rounded,
      TodayState.vacation => Icons.beach_access_rounded,
      TodayState.paused => Icons.pause_rounded,
      _ => null,
    };
    final (String? chip, Color? chipColor) = switch (item.state) {
      TodayState.settled => ('Missed', AppColors.fail),
      TodayState.skipped => ('Skipped', null),
      TodayState.frozen => ('Frozen', null),
      TodayState.vacation => ('Vacation', null),
      TodayState.paused => ('Paused', null),
      TodayState.todo when readOnly => ('Open', null),
      TodayState.unknown => (readOnly ? 'No result' : 'Unavailable', null),
      _ => (null, null),
    };
    final undo = !readOnly && done && c.canUndo(h);
    // zinc's streak for this habit, on today's rows that are open or done.
    final streak = !readOnly && (item.open || done)
        ? h.status.currentStreak
        : 0;

    final content = AnimatedBuilder(
      animation: _burst,
      builder: (context, _) {
        final v = _burst.value;
        return Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _pad,
                vertical: 12,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _HabitIcon(habit: h, icon: icon),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h.name ?? 'Habit',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: item.open ? null : t.muted,
                                decoration: done
                                    ? TextDecoration.lineThrough
                                    : null,
                                decorationColor: t.muted.withValues(
                                  alpha: t.muted.a * v,
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            if (challengeLine(
                                  context
                                      .watch<CircleWeekController?>()
                                      ?.quests,
                                  h.id,
                                )
                                case final line?)
                              Text(
                                line,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: t.muted,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            else
                              _meta(context, h),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (streak > 0) ...[
                        _RowStreak(streak),
                        const SizedBox(width: 4),
                      ],
                      if (open && !nfcOpen)
                        _CheckButton(
                          name: h.name ?? 'habit',
                          nfc: h.proof == 'nfc',
                          busy: busy,
                          onTap: busy ? null : () => _check(context, c, h),
                        )
                      else if (done)
                        _DoneCheck(
                          name: h.name ?? 'habit',
                          scale: _pop(v),
                          busy: busy,
                          onTap: undo && !busy
                              ? () => _askUndo(context, c, h)
                              : null,
                        )
                      else if (chip != null)
                        _Chip(label: chip, color: chipColor),
                    ],
                  ),
                  if (nfcOpen)
                    _NfcActions(
                      name: h.name ?? 'habit',
                      busy: busy,
                      onScan: () => _check(context, c, h),
                      onCheckIn: () => _complete(c, h),
                    ),
                ],
              ),
            ),
            if (v < 1)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: color.withValues(alpha: 0.28 * (1 - v)),
                  ),
                ),
              ),
          ],
        );
      },
    );

    final Widget body = !open || h.id == null
        ? content
        : Dismissible(
            key: ValueKey('skip-${h.id}'),
            // With none left, the swipe offers the upgrade instead.
            direction: busy
                ? DismissDirection.none
                : DismissDirection.endToStart,
            // The row stays; the reload marks it skipped once the skip lands.
            confirmDismiss: (_) async {
              unawaited(_skip(context, c, h));
              return false;
            },
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              color: t.track,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fast_forward_rounded, size: 18, color: t.muted),
                  const SizedBox(width: 6),
                  Text(
                    'Skip · ${c.skipsLeft} left',
                    style: theme.textTheme.labelLarge?.copyWith(color: t.muted),
                  ),
                ],
              ),
            ),
            child: content,
          );
    // Screen readers can't swipe: the same skip as an action.
    final actions = {
      ...widget.moves,
      if (open && h.id != null && !busy)
        const CustomSemanticsAction(label: 'Skip today'): () =>
            unawaited(_skip(context, c, h)),
    };

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
          customSemanticsActions: actions.isEmpty ? null : actions,
          child: Pressable(
            onTap: readOnly ? null : () => _openHabit(context, c, item),
            scale: 0.99,
            child: _Card(child: body),
          ),
        ),
        // Dots burst out of the check, over the card's edge.
        Positioned(
          right: _pad + 4 + 17,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(
              child: AnimatedBuilder(
                animation: _burst,
                builder: (_, _) => _burst.value >= 1
                    ? const SizedBox.shrink()
                    : CustomPaint(
                        painter: _BurstPainter(_burst.value, color, t.accent),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A habit's streak on its row: a small flame and the days.
class _RowStreak extends StatelessWidget {
  final int days;
  const _RowStreak(this.days);

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Semantics(
      label: '$days day streak',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department_rounded, size: 14, color: t.muted),
          const SizedBox(width: 1),
          Text(
            '$days',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: t.muted,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// The check's pop: from 0.3 up past full size, then settling at 1.
double _pop(double v) {
  if (v >= 1) return 1;
  if (v < 0.6) return 0.3 + 0.88 * Curves.easeOut.transform(v / 0.6);
  return 1.18 - 0.18 * Curves.easeInOut.transform((v - 0.6) / 0.4);
}

/// 12 dots flying out of a point and fading, in the habit's color and the
/// accent.
class _BurstPainter extends CustomPainter {
  final double t;
  final Color a, b;
  const _BurstPainter(this.t, this.a, this.b);

  @override
  void paint(Canvas canvas, Size size) {
    final d = 36 * Curves.easeOut.transform(t);
    final r = 3.2 * (1 - 0.7 * t);
    for (var k = 0; k < 12; k++) {
      final angle = k / 12 * 2 * math.pi;
      final paint = Paint()..color = (k.isOdd ? a : b).withValues(alpha: 1 - t);
      canvas.drawCircle(
        Offset(math.cos(angle) * d, math.sin(angle) * d),
        r,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

/// Scan tag and Check in under an open NFC habit, as in mockup v3. Scanning
/// can fail or the tag can be away from home, so checking in by hand stays.
class _NfcActions extends StatelessWidget {
  final String name;
  final bool busy;
  final VoidCallback onScan;
  final VoidCallback onCheckIn;
  const _NfcActions({
    required this.name,
    required this.busy,
    required this.onScan,
    required this.onCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final theme = Theme.of(context);
    Widget button(
      String label,
      String semantics,
      bool primary,
      VoidCallback tap,
    ) => Expanded(
      child: Semantics(
        container: true,
        button: true,
        enabled: !busy,
        label: semantics,
        onTap: busy ? null : tap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: busy ? null : tap,
          child: AnimatedOpacity(
            duration: GlassMotion.of(context, GlassMotion.fast),
            opacity: busy ? 0.45 : 1,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: primary ? t.accent : t.separator,
                borderRadius: BorderRadius.circular(
                  isCupertino(context) ? 17 : 30,
                ),
              ),
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: primary ? t.onAccent : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          button('Scan tag', 'Scan the tag for $name', true, onScan),
          const SizedBox(width: 10),
          button('Check in', 'Check in $name by hand', false, onCheckIn),
        ],
      ),
    );
  }
}

/// The round check button for every habit but an open NFC one.
class _CheckButton extends StatelessWidget {
  final String name;
  final bool nfc;
  final bool busy;
  final VoidCallback? onTap;
  const _CheckButton({
    required this.name,
    required this.nfc,
    required this.busy,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    // Its own node, so screen readers (and Android's Robo) reach the check
    // apart from the card, whose tap opens the habit.
    return Semantics(
      container: true,
      button: true,
      label: nfc ? 'Scan the tag for $name' : 'Complete $name',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: AnimatedSwitcher(
            duration: GlassMotion.of(context, GlassMotion.fast),
            child: busy
                ? SizedBox.square(
                    key: const ValueKey('busy'),
                    dimension: 34,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: t.muted,
                      ),
                    ),
                  )
                : Container(
                    key: const ValueKey('check'),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: t.muted, width: 1.6),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The green check of a done habit. Tappable only when the check-in can be
/// taken back.
class _DoneCheck extends StatelessWidget {
  final String name;
  final double scale;
  final bool busy;
  final VoidCallback? onTap;
  const _DoneCheck({
    required this.name,
    required this.scale,
    required this.busy,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Semantics(
      container: true,
      button: onTap != null,
      label: onTap != null ? 'Done. Undo $name' : 'Done',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.accent,
              ),
              child: busy
                  ? Padding(
                      padding: const EdgeInsets.all(9),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: t.onAccent,
                      ),
                    )
                  : Icon(Icons.check_rounded, size: 20, color: t.onAccent),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Read 10 pages done" with Undo, for 5 seconds after a manual check-in.
class _UndoBar extends StatelessWidget {
  final String name;
  final VoidCallback onUndo;
  const _UndoBar({super.key, required this.name, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return Semantics(
      liveRegion: true,
      child: Glass(
        blur: true,
        strong: true,
        radius: _radius,
        padding: const EdgeInsets.fromLTRB(_pad, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.check_circle_rounded, size: 20, color: t.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$name done',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Pressable(
              onTap: onUndo,
              // Its own node, apart from the bar's "done" message.
              child: Semantics(
                container: true,
                button: true,
                label: 'Undo',
                onTap: onUndo,
                excludeSemantics: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: t.track,
                    borderRadius: const BorderRadius.all(Radius.circular(12)),
                  ),
                  child: Text(
                    'Undo',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: t.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color? color;
  const _Chip({required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.track,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: color ?? t.muted,
          ),
        ),
      ),
    );
  }
}

/// The end of the page: freezes, skips and vacation as 3 equal boxes. Freezes
/// and skips explain themselves; Vacation opens the vacation list.
class _SafetyNets extends StatelessWidget {
  final DashboardController c;
  final BuffersController buffers;
  const _SafetyNets({required this.c, required this.buffers});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final freezes = freezeSummary(buffers.balance, loading: buffers.loading);
    final vacation = switch (buffers.vacationOn) {
      null => buffers.loading ? '…' : '—',
      true => 'On',
      false => 'Off',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
          child: Text(
            'Safety nets',
            style: theme.textTheme.labelLarge?.copyWith(
              color: t.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _NetBox(
                icon: Icons.ac_unit_rounded,
                color: AppColors.freeze,
                value: freezes.value,
                label: 'Freezes',
                semanticLabel: freezes.label,
                onTap: () => _showSafetyNets(context, buffers),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NetBox(
                icon: Icons.fast_forward_rounded,
                value: '${c.skipsLeft}/${c.totalSkip}',
                label: 'Skips',
                onTap: () => _showSafetyNets(context, buffers),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _NetBox(
                icon: Icons.beach_access_rounded,
                color: AppColors.vacation,
                value: vacation,
                label: 'Vacation',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const VacationListView()),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NetBox extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final String value;
  final String label;

  /// What a screen reader says instead of "label, value".
  final String? semanticLabel;
  final VoidCallback onTap;
  const _NetBox({
    required this.icon,
    required this.value,
    required this.label,
    required this.onTap,
    this.color,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return Semantics(
      button: true,
      label: semanticLabel ?? '$label, $value',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Glass(
          strong: true,
          soft: true,
          radius: const BorderRadius.all(Radius.circular(18)),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color ?? t.muted),
              const SizedBox(height: 6),
              Text(
                value,
                maxLines: 1,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: t.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last 7 days in the top block, today last and picked by default. A
/// past day opens read only. A dot marks a day zinc counts as perfect.
class _WeekStrip extends StatelessWidget {
  final DateTime today;
  final DateTime? selected;
  final void Function(DateTime day, {required bool isToday}) onPick;

  /// Whether the day [back] days before today was perfect.
  final bool Function(int back) perfect;
  const _WeekStrip({
    required this.today,
    required this.selected,
    required this.onPick,
    required this.perfect,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var back = 6; back >= 0; back--)
          Expanded(
            child: _day(
              context,
              DateTime(today.year, today.month, today.day - back),
              isToday: back == 0,
              perfect: perfect(back),
            ),
          ),
      ],
    );
  }

  Widget _day(
    BuildContext context,
    DateTime day, {
    required bool isToday,
    required bool perfect,
  }) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final fg = theme.colorScheme.onSurface;
    final bg = theme.colorScheme.surface;
    final on = isToday ? selected == null : selected == day;
    final name = isToday ? 'Today' : _dateCaption(day);
    return Semantics(
      button: true,
      selected: on,
      label: perfect ? '$name, a perfect day' : name,
      excludeSemantics: true,
      child: Pressable(
        onTap: () => onPick(day, isToday: isToday),
        child: AnimatedContainer(
          duration: GlassMotion.of(context, GlassMotion.fast),
          height: 50,
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: on ? fg : Colors.transparent,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          // One line each, shrunk to fit narrow cells or large text.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  isToday
                      ? 'Today'
                      : _weekdayNames[day.weekday - 1].substring(0, 3),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: on ? bg.withValues(alpha: 0.7) : t.muted,
                  ),
                ),
                Text(
                  '${day.day}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: on ? bg : fg,
                  ),
                ),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: perfect ? t.accent : Colors.transparent,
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

void _showSafetyNets(BuildContext context, BuffersController buffers) {
  showGlassSheet<void>(
    context,
    (ctx) => SafeArea(
      // Long rules and large text scroll inside the sheet on small phones.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your safety nets',
              style: Theme.of(
                ctx,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            ListenableBuilder(
              listenable: buffers,
              builder: (ctx, _) => _FreezeInfo(buffers),
            ),
            _infoRow(
              ctx,
              Icons.fast_forward_rounded,
              null,
              'Skips',
              'You choose these. Swipe a habit left when you '
                  'know you won’t do it today — it won’t break your streak or '
                  'charge you. Limited to a monthly allowance.',
            ),
            _infoRow(
              ctx,
              Icons.beach_access_rounded,
              AppColors.vacation,
              'Vacation',
              'Pause all habits for a date range, for longer breaks. No misses '
                  'and no charges while a vacation is active. Tap Vacation to plan one.',
            ),
          ],
        ),
      ),
    ),
  );
}

/// The Freezes part of the safety-net sheet: the server's balance, then the
/// rules zinc's policy allows the app to state.
class _FreezeInfo extends StatelessWidget {
  final BuffersController buffers;
  const _FreezeInfo(this.buffers);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final b = buffers.balance;
    final status = switch (b) {
      null when buffers.loading => 'Loading freeze balance…',
      null => 'Balance unavailable',
      _ when b.cap <= 0 => 'No freezes on your plan',
      _ => '${b.balance} of ${b.cap} available',
    };
    final policy = b?.freezePolicy;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.ac_unit_rounded, color: AppColors.freeze, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Freezes',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  status,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (buffers.stale)
                  Text(
                    'Last updated balance. It couldn’t refresh just now.',
                    style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
                  ),
                if (buffers.error != null && !buffers.loading)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GlassTextButton(
                      label: 'Retry',
                      onPressed: buffers.load,
                    ),
                  ),
                if (isStarterWeekly(policy)) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Start once, then earn',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: t.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  freezeRules(policy, buffers.plans),
                  style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _infoRow(
  BuildContext context,
  IconData icon,
  Color? color,
  String title,
  String body,
) {
  final theme = Theme.of(context);
  final t = GlassTokens.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color ?? t.muted, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// New habit, as in mockup D: a glass bar fixed above the tab bar, so it
/// stays in reach while Today scrolls. Screen readers also hear how many more
/// the plan allows. At the limit it still opens New habit, which offers the
/// upgrade.
class _NewHabitDock extends StatelessWidget {
  final int count;
  final BuffersController buffers;
  final VoidCallback onTap;
  const _NewHabitDock({
    required this.count,
    required this.buffers,
    required this.onTap,
  });

  static const height = 49.0;

  /// The list's extra bottom room: the bar and the 12 under it.
  static const space = height + 12;

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final max = buffers.habitsMax;
    final plan = tierLabel(buffers.tier ?? '');
    final left = max == null ? null : max - count;
    final note = left == null || plan.isEmpty
        ? null
        : left > 0
        ? '$left more on $plan'
        : 'You have used all $max on $plan';
    final radius = BorderRadius.circular(isCupertino(context) ? 17 : 28);
    return Semantics(
      button: true,
      label: note == null ? 'New habit' : 'New habit. $note',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.97,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  color: t.strongFill,
                  borderRadius: radius,
                  border: Border.all(color: t.edge),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_rounded, size: 21, color: t.accent),
                    const SizedBox(width: 8),
                    Text(
                      'New habit',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: t.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyState({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final followsPhone = context.watch<SessionController>().followPhoneTimezone;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GlassMessage(
        icon: Icons.task_alt_rounded,
        tint: GlassTokens.of(context).accent,
        title: 'Make your first habit',
        body: followsPhone
            ? 'Choose what to do and on which days. Your timezone '
                  'already follows your phone.'
            : 'Choose what to do and on which days.',
        actions: [GlassButton(label: 'Create a habit', onPressed: onCreate)],
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: GlassMessage(
            icon: Icons.cloud_off_rounded,
            tint: Theme.of(context).colorScheme.error,
            title: 'Could not load Today',
            body: message,
            actions: [GlassButton(label: 'Retry', onPressed: onRetry)],
          ),
        ),
      ),
    );
  }
}

/// A saved Today from an earlier day: dimmed and not tappable until today's
/// arrives (instead of a full-screen loader).
Widget _dimWhenStale(Key key, bool stale, Widget sliver) => SliverIgnorePointer(
  key: key,
  ignoring: stale,
  sliver: SliverOpacity(opacity: stale ? 0.55 : 1, sliver: sliver),
);
