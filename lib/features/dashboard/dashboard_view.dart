import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit, RenderProxyBox;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../core/launch_timeline.dart';
import '../../core/navigation.dart';
import '../../core/problem.dart';
import '../../data/visit_repository.dart';
import '../../generated/zinc/models/habit_overview_habit_res.dart';
import '../../services/notification_service.dart';
import '../../session/session_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/glass.dart';
import '../../theme/habit_colors.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_tab_bar.dart';
import '../../widgets/app_loader.dart';
import '../habit/create_habit_view.dart';
import '../habit/habit_picture.dart';
import '../habit/habit_editor_view.dart';
import '../friends/friends_view.dart';
import '../inbox/inbox_bell.dart';
import '../nfc/nfc_deep_links.dart';
import '../nfc/nfc_service.dart';
import '../nfc/tap_complete_view.dart';
import '../profile/profile_view.dart';
import '../subscription/freeze_policy.dart';
import '../subscription/tier.dart';
import '../subscription/billing_notices.dart';
import '../subscription/upgrade_sheet.dart';
import '../vacation/vacation_list_view.dart';
import '../visit/visit_card.dart';
import '../visit/visit_controller.dart';
import '../visit/visit_sheet.dart';
import 'buffers_controller.dart';
import 'circle_week.dart';
import 'circle_week_controller.dart';
import 'dashboard_controller.dart';
import 'owed.dart';
import 'row_hint.dart';
import 'tag_check_in_sheet.dart';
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
  _openEditor(context, c, habitId: id, enabled: item.habit.enabled);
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
  // The skip's own two light taps play once zinc saves it (_watchChecks).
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
        'You used all ${c.totalSkip}. '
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

/// The tick: a tag habit opens the tag sheet (scan, or check in without the
/// tag); any other habit checks in (a Strava habit can still be checked in
/// by hand).
Future<void> _check(
  BuildContext context,
  DashboardController c,
  HabitOverviewHabitRes h,
) async {
  if (h.proof != 'nfc') return _complete(c, h);
  final res = await showTagCheckInSheet(context, h.name ?? 'This habit');
  if (res == null || !context.mounted) return;
  final tagId = res.tagId;
  if (tagId == null) return _complete(c, h);
  // Today reloads when the tap screen closes (didPopNext).
  await Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => TapCompleteView(tagId: tagId)));
}

enum _RowAction { skip, complete, edit }

/// Tapping an open habit's name: a panel with Skip, a big Complete tick
/// (Scan tag on a tag habit) and Edit. The panel closes before anything
/// opens, so the tag sheet never stacks on it.
Future<void> _rowActions(
  BuildContext context,
  DashboardController c,
  TodayItem item,
) async {
  final h = item.habit;
  final pick = await showGlassSheet<_RowAction>(
    context,
    (ctx) => _RowPanel(name: h.name ?? 'Habit', nfc: h.proof == 'nfc'),
  );
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case _RowAction.skip:
      await _skip(context, c, h);
    case _RowAction.complete:
      await _check(context, c, h);
    case _RowAction.edit:
      _openHabit(context, c, item);
  }
}

/// A widget's Scan tag: scans at once, straight to the tag result screen.
Future<void> _scanTag(BuildContext context, HabitOverviewHabitRes h) async {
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
        '${problem.displayMessage} You can still tap the tick.',
      );
  }
}

/// A row's second line, as the Cover mockup has it: the time in the phone's
/// clock format, or Anytime, then the proof and the stake ("6:00 pm · $5").
Widget _meta(
  BuildContext context,
  HabitOverviewHabitRes h, {
  TextStyle? style,
}) {
  final t = GlassTokens.of(context);
  final minutes = sortTimeOf(h);
  final time = minutes == null
      ? 'Anytime'
      : MaterialLocalizations.of(context).formatTimeOfDay(
          TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        );
  final amount = h.stake.amount;
  final stake = amount <= 0
      ? null
      : (h.stake.currency == null || h.stake.currency == 'USD'
                ? '\$'
                : '${h.stake.currency} ') +
            (amount == amount.roundToDouble()
                ? amount.toStringAsFixed(0)
                : amount.toStringAsFixed(2));
  final base = (style ?? Theme.of(context).textTheme.bodySmall)?.copyWith(
    color: t.muted,
  );
  if (h.proof != 'nfc') {
    return Text(
      [time, ?proofLabel(h), ?stake].join(' · '),
      style: base,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
  // A tag habit: the tag in the accent, as option J has it.
  final size = (base?.fontSize ?? 13) + 2;
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$time · '),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 3),
            child: TagGlyph(size: size, color: t.accent),
          ),
        ),
        TextSpan(
          text: 'Tag',
          style: TextStyle(color: t.accent, fontWeight: FontWeight.w600),
        ),
        if (stake != null) TextSpan(text: ' · $stake'),
      ],
    ),
    style: base,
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
        // The visit streak: 1 visit per day the app is opened, and Today's card.
        ChangeNotifierProvider(
          create: (ctx) {
            final session = ctx.read<SessionController>();
            return VisitController(
              VisitRepository(session.auth.makeApiClient()),
              session.userId,
              timezone: () => session.config?.timezone,
            );
          },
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _openVisit());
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
    _scanTag(context, item.habit);
  }

  String? _timezone;

  /// Counts today's visit. The card shows only when this open lands on
  /// Today, not from a reminder or an NFC tag.
  Future<void> _openVisit() async {
    if (!mounted) return;
    final visits = context.read<VisitController>();
    final links = _links;
    var action = links?.pendingTagId != null || links?.pendingScan != null;
    action = action || await NotificationService.instance.openedFromReminder();
    if (!mounted) return;
    await visits.open(onToday: _tab == 0 && !action);
  }

  int _tab = 0;

  // Friends and Me are built on first visit, so launch loads only Today.
  final _seen = {0};

  void _selectTab(int tab) {
    if (tab == _tab) return;
    // Leaving Today ends the visit card for the day.
    if (_tab == 0) context.read<VisitController>().dismiss();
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
  void didPushNext() {
    // A new page (not a sheet over Today) leaves Today: the card ends.
    if (routeObserver.top is PageRoute) {
      context.read<VisitController>().dismiss();
    }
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
      _openVisit();
    }
    // Backgrounding ends the visit card for the day.
    if (state == AppLifecycleState.paused && mounted) {
      context.read<VisitController>().dismiss();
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

  /// The habit whose row is swiped open, if any: one at a time.
  final _openRow = ValueNotifier<String?>(null);

  /// The first swipe that opens a row also retires the hint.
  void _revealed() {
    if (_openRow.value != null) RowHint.instance.dismiss();
  }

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
    _openRow.addListener(_revealed);
  }

  @override
  void dispose() {
    widget.c.removeListener(_watchChecks);
    _openRow.dispose();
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
  /// on the last change and is done (or skipped) on this one. Check-ins that
  /// arrive from elsewhere (Strava, the widget, a tag) pass quietly.
  void _watchChecks() {
    final c = widget.c;
    final plan = c.plan;
    for (final i in plan.items) {
      final id = i.habit.id;
      if (id == null || !_busyBefore.contains(id)) continue;
      if (i.state == TodayState.skipped && !c.isBusy(i.habit)) {
        _skipped();
      } else if (i.state == TodayState.done && !_linger.containsKey(id)) {
        _celebrate(id, lastOne: plan.next == null);
      }
    }
    _busyBefore = {
      for (final i in plan.items)
        if (c.isBusy(i.habit)) ?i.habit.id,
    };
  }

  /// A saved skip: two quick light taps, softer than a completion's buzz.
  void _skipped() {
    HapticFeedback.lightImpact();
    _beat?.cancel();
    _beat = Timer(
      const Duration(milliseconds: 120),
      HapticFeedback.lightImpact,
    );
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

  // Add habit's pill: hidden after scrolling 20 down, back after 12 up or at
  // either end. [_anchor] is where it last changed or was confirmed.
  bool _pillShown = true;
  double _anchor = 0;
  ScrollPosition? _position;

  /// Where the person last scrolled to: the end of the list.
  bool _atEnd = false;

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    // A scroll closes a row that was swiped open.
    if (n.dragDetails != null) _openRow.value = null;
    _position = Scrollable.maybeOf(n.context!)?.position;
    final m = n.metrics, y = m.pixels;
    final atEnd = _atEnd = y > 0 && m.maxScrollExtent - y < 3;
    if (y <= 2 || atEnd || y < _anchor - 12 || y > _anchor + 20) {
      final shown = !(y > _anchor + 20 && !atEnd && y > 2);
      if (shown != _pillShown) setState(() => _pillShown = shown);
      _anchor = y;
    }
    return false;
  }

  // The Undo bar's height, so the list keeps room for it while it shows.
  double _undoHeight = 0;

  void _undoSized(Size size) {
    if (!mounted || size.height == _undoHeight) return;
    // Scrolled to the end of the list: stay there as the room grows.
    final p = _position;
    setState(() => _undoHeight = size.height);
    if (!_atEnd || p == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && p.hasContentDimensions) p.jumpTo(p.maxScrollExtent);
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
    final visits = context.watch<VisitController>();
    final greeting = day == null ? visits.greeting : null;
    return _Hero(
      greeting: greeting == null
          ? null
          : VisitCard(
              key: ValueKey(greeting.streak.today),
              greeting: greeting,
              hour: now.hour,
              onOpen: () => showVisitSheet(context),
              onClose: visits.dismiss,
            ),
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
      if (day == null) ('billing', const BillingNotices()),
      if (c.habits.isEmpty)
        (
          'empty',
          _EmptyState(
            label: _addLabel(0, buffers),
            onCreate: () => _openEditor(context, c),
          ),
        )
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
        if (day == null && first.any((i) => i.open))
          (
            'hint',
            ValueListenableBuilder<bool>(
              valueListenable: RowHint.instance,
              builder: (_, show, _) => show
                  ? _RowHintLine(onDismiss: RowHint.instance.dismiss)
                  : const SizedBox.shrink(),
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
    final top = MediaQuery.paddingOf(context).top;
    // Add habit: the pill on today's list once there are habits (never on a
    // past day or a saved list from an earlier day); with none yet, the
    // empty page's header and card offer it instead. Its room is kept while
    // it hides, so the last row is never under it.
    final pill = c.habits.isNotEmpty && day == null && !c.stale;
    final pillSpace = pill ? _AddHabitPill.heightOf(context) + 12 : 0.0;
    // A screen reader keeps the pill in place.
    final pillShown = _pillShown || MediaQuery.of(context).accessibleNavigation;
    final addLabel = _addLabel(c.habits.length, buffers);
    void add() => _openEditor(context, c);
    final offerId = day == null ? c.undoOffer : null;
    _watchOffer(c.undoOffer);
    final offer = offerId == null
        ? null
        : c.habits.where((h) => h.id == offerId).firstOrNull;
    final undoSpace = offer == null ? 0.0 : _undoHeight + 12;
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        if (c.habits.isEmpty)
          SliverPersistentHeader(
            pinned: true,
            delegate: _QuietHeader(top: top, label: addLabel, onAdd: add),
          )
        else
          // Frosts the status bar once the page scrolls under it.
          SliverPersistentHeader(pinned: true, delegate: _StatusShade(top)),
        // Pull-to-refresh reloads both the overview and the safety nets.
        CupertinoSliverRefreshControl(
          onRefresh: () => Future.wait([c.load(quiet: true), buffers.load()]),
        ),
        if (c.habits.isNotEmpty)
          SliverToBoxAdapter(child: _hero(context, plan, circle, now)),
        // One scroll view for every section, so dragging a row to an edge
        // scrolls Today.
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            4,
            16,
            pillSpace + 12 + bottom + undoSpace,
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

    return Stack(
      children: [
        Positioned.fill(
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: _onScroll,
            child: _OpenRow(open: _openRow, child: scroll),
          ),
        ),
        if (pill)
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + bottom,
            child: Center(
              child: _AddHabitPill(
                label: addLabel,
                shown: pillShown,
                onTap: add,
              ),
            ),
          ),
        // For 5 seconds after a manual check-in, 12 above Add habit.
        Positioned(
          left: 16,
          right: 16,
          bottom: 12 + bottom + pillSpace,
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
                : _SizeReport(
                    key: ValueKey(offer.id ?? offer.name),
                    onSize: _undoSized,
                    child: _UndoBar(
                      name: offer.name ?? 'Habit',
                      onUndo: () {
                        HapticFeedback.lightImpact();
                        c.undo(offer);
                      },
                    ),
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
  /// Today's visit card, on the first Today session of a new day.
  final Widget? greeting;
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
    required this.greeting,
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
    final strip = this.strip, child = this.child, greeting = this.greeting;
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
                    // The visit card stands in for the habit streak pill.
                    if (streak > 0 && greeting == null) ...[
                      _StreakPill(days: streak, lit: lit, onTap: onStreak),
                      const SizedBox(width: 10),
                    ],
                    const InboxBell(),
                  ],
                ),
              ),
              // The card can arrive after Today draws (it waits for zinc on a
              // new phone): grow into place instead of jumping the rows.
              // Not AnimatedSize: here it restarts during layout and asserts.
              AnimatedSwitcher(
                duration: GlassMotion.of(context, GlassMotion.fast),
                switchInCurve: GlassMotion.curve,
                // Only the incoming child shows: a closed card leaves at
                // once, since a dismissed Dismissible must leave the tree.
                layoutBuilder: (current, _) =>
                    current ?? const SizedBox.shrink(),
                transitionBuilder: (child, animation) => SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
                child: greeting == null
                    ? const SizedBox(
                        key: ValueKey('no-card'),
                        width: double.infinity,
                      )
                    : Padding(
                        key: const ValueKey('card'),
                        padding: const EdgeInsets.only(top: 8),
                        child: greeting,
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
                  color: lit ? AppColors.streakOf(context) : t.muted,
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

/// 28 paper pieces thrown up from the middle of the bar, in the confetti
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

/// A title above a part of Today's list: 18 bold, as in the Cover spec.
class _ListHeader extends StatelessWidget {
  final String title;
  const _ListHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
      child: Semantics(
        header: true,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.45,
          ),
        ),
      ),
    );
  }
}

/// "Done today · 3": one row, under a thin line, that shows or hides the
/// habits finished today.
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
    final fg = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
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
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.separator, width: 0.5)),
            ),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  const SizedBox(width: 2),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: GlassMotion.of(context, GlassMotion.fast),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 2),
                ],
              ),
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
        child: _row(index, lifted: true),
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
  if (!ok) return;
  HapticFeedback.lightImpact();
  await c.undo(h);
}

/// One habit as a Cover row, with no card: its picture, name (2 lines) and
/// time · proof · stake, its streak, then the outlined tick while it's open,
/// a filled tick once done, or a word for how the day went. The picture is
/// the same in every state. Tap an open habit's name for Skip, Complete and
/// Edit, or swipe it right for Skip and left for Edit. Completing it plays a
/// short celebration.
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
    final open = item.open && !readOnly;
    final done = item.state == TodayState.done;
    final busy = c.isBusy(h);
    final dark = theme.brightness == Brightness.dark;
    final (String? status, Color? statusColor) = switch (item.state) {
      TodayState.settled => (
        'Missed',
        dark ? const Color(0xFFFDA4AF) : const Color(0xFFB91C1C),
      ),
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
    final name = h.name ?? 'Habit';
    // Large text or a narrow screen: the streak moves under the name.
    final large = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
    final below = large || MediaQuery.sizeOf(context).width < 360;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: large ? 88 : 76),
            child: _SwipeShift(
              mask: below,
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          HabitArt(shownPicture(h.pictureKey, h.name)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontSize: 16,
                                    height: 21 / 16,
                                    letterSpacing: -0.25,
                                    fontWeight: FontWeight.w600,
                                    color: item.open ? null : t.muted,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                _meta(
                                  context,
                                  h,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 13,
                                    height: 18 / 13,
                                  ),
                                ),
                                if (below && streak > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: _RowStreak(streak),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                      ),
                    ),
                  ),
                  _SwipeFade(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!below && streak > 0) ...[
                          _RowStreak(streak),
                          const SizedBox(width: 4),
                        ],
                        if (open)
                          _CheckButton(
                            name: name,
                            nfc: h.proof == 'nfc',
                            busy: busy,
                            onTap: busy ? null : () => _check(context, c, h),
                          )
                        else if (done)
                          AnimatedBuilder(
                            animation: _burst,
                            builder: (_, _) => _DoneCheck(
                              name: name,
                              scale: _pop(_burst.value),
                              busy: busy,
                              onTap: undo && !busy
                                  ? () => _askUndo(context, c, h)
                                  : null,
                            ),
                          )
                        else if (status != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 5),
                            child: Text(
                              status,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: statusColor ?? t.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    // Screen readers can't swipe: the same skip as an action.
    final actions = {
      ...widget.moves,
      if (open && h.id != null && !busy)
        const CustomSemanticsAction(label: 'Skip today'): () =>
            unawaited(_skip(context, c, h)),
    };

    final rows = _OpenRow.of(context);
    // An open habit's name opens its actions; any other row opens Edit. A
    // tap on a swiped-open row only closes it. Past days are read only.
    void tap() {
      if (rows != null && rows.value == h.id) {
        rows.value = null;
      } else if (open) {
        _rowActions(context, c, item);
      } else {
        _openHabit(context, c, item);
      }
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        _SwipeRow(
          id: h.id ?? name,
          enabled: open && h.id != null && !busy,
          onSkip: () => _skip(context, c, h),
          onEdit: () => _openHabit(context, c, item),
          child: Semantics(
            customSemanticsActions: actions.isEmpty ? null : actions,
            child: Pressable(
              onTap: readOnly ? null : tap,
              scale: 0.99,
              child: content,
            ),
          ),
        ),
        // Dots burst out of the tick, in the accent.
        Positioned(
          right: 2 + 24,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Center(
              child: AnimatedBuilder(
                animation: _burst,
                builder: (_, _) => _burst.value >= 1
                    ? const SizedBox.shrink()
                    : CustomPaint(
                        painter: _BurstPainter(_burst.value, t.accent),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Today's open row, shared by its rows so one opens at a time.
class _OpenRow extends InheritedNotifier<ValueNotifier<String?>> {
  const _OpenRow({required ValueNotifier<String?> open, required super.child})
    : super(notifier: open);

  static ValueNotifier<String?>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_OpenRow>()?.notifier;
}

/// Swipe an open habit right for Skip or left for Edit. The habit slides off
/// as a raised surface whose exposed corners round to 24, and a pill grows
/// from the screen edge under it. A swipe only reveals the action: past 32
/// the row settles 84 open, and a tap on the action acts once it has
/// settled. A tap elsewhere or a scroll closes it. Drags that start in the
/// system's gesture edges are left to the system. With Reduce Motion the row
/// follows the finger and snaps, with no shadow and a full-size pill.
class _SwipeRow extends StatefulWidget {
  final String id;
  final bool enabled;
  final VoidCallback onSkip, onEdit;
  final Widget child;
  const _SwipeRow({
    required this.id,
    required this.enabled,
    required this.onSkip,
    required this.onEdit,
    required this.child,
  });

  @override
  State<_SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<_SwipeRow>
    with SingleTickerProviderStateMixin {
  // Open width; past it a drag stretches up to 6 more at 18% of the finger.
  static const _reveal = 84.0, _threshold = 32.0, _stretch = 6.0;

  /// How far the moving surface reaches past the list's 16 on each side,
  /// so it ends 10 from the screen edge, with the content where it was.
  static const _bleed = 6.0;
  static const _ease = Cubic(0.22, 1, 0.36, 1);
  late final _x = AnimationController.unbounded(vsync: this);
  ValueNotifier<String?>? _open;
  bool _ignore = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final open = _OpenRow.of(context);
    if (open == _open) return;
    _open?.removeListener(_follow);
    _open = open?..addListener(_follow);
  }

  @override
  void didUpdateWidget(_SwipeRow old) {
    super.didUpdateWidget(old);
    // Checked in, skipped or saving: the row closes.
    if (!widget.enabled && _x.value != 0) {
      _x.value = 0;
      final open = _open;
      if (open?.value == widget.id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (open!.value == widget.id) open.value = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _open?.removeListener(_follow);
    _x.dispose();
    super.dispose();
  }

  void _follow() {
    if (_open?.value != widget.id && _x.value != 0) _settle(0);
  }

  /// Eases to [to] in 100 to 170 ms: shorter for a short distance or a fast
  /// release ([speed] in px/s).
  void _settle(double to, [double speed = 0]) {
    final d = (to - _x.value).abs();
    if (d < 0.1 || MediaQuery.disableAnimationsOf(context)) {
      _x.value = to;
      return;
    }
    final k = (d / _reveal - speed.abs() / 3000).clamp(0.0, 1.0);
    _x.animateTo(
      to,
      duration: Duration(microseconds: ((100 + 70 * k) * 1000).round()),
      curve: _ease,
    );
  }

  void _close() {
    if (_open?.value == widget.id) _open!.value = null;
    _settle(0);
  }

  void _down(DragDownDetails d) {
    final edges = MediaQuery.systemGestureInsetsOf(context);
    final x = d.globalPosition.dx;
    _ignore =
        x < edges.left || x > MediaQuery.sizeOf(context).width - edges.right;
  }

  void _start(DragStartDetails _) {
    if (_ignore) return;
    _x.stop();
    // Another open row closes as this one moves.
    if (_open?.value != widget.id) _open?.value = null;
  }

  void _update(DragUpdateDetails d) {
    if (_ignore) return;
    final x = _x.value, dx = d.delta.dx;
    var next = x + dx;
    if (next.abs() > _reveal && next.sign == dx.sign) {
      final from = math.max(_reveal, x.abs());
      next =
          next.sign *
          math.min(_reveal + _stretch, from + .18 * (next.abs() - from));
    }
    _x.value = next.clamp(-_reveal - _stretch, _reveal + _stretch);
  }

  void _end([DragEndDetails? d]) {
    if (_ignore) return;
    final v = _x.value;
    if (v.abs() > _threshold) {
      _settle(_reveal * v.sign, d?.primaryVelocity ?? 0);
      _open?.value = widget.id;
    } else {
      _close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final still = MediaQuery.disableAnimationsOf(context);
    final large = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
    final surface = dark ? const Color(0xFF27292B) : Colors.white;
    final rim = dark ? const Color(0x26FFFFFF) : const Color(0x10121B26);
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: _bleed),
      child: _SwipeScope(x: _x, child: widget.child),
    );
    return LayoutBuilder(
      builder: (context, box) => OverflowBox(
        minWidth: box.maxWidth + 2 * _bleed,
        maxWidth: box.maxWidth + 2 * _bleed,
        fit: OverflowBoxFit.deferToChild,
        child: TapRegion(
          onTapOutside: (_) {
            if (_open?.value == widget.id) _close();
          },
          child: GestureDetector(
            onHorizontalDragDown: on ? _down : null,
            onHorizontalDragStart: on ? _start : null,
            onHorizontalDragUpdate: on ? _update : null,
            onHorizontalDragEnd: on ? _end : null,
            onHorizontalDragCancel: on ? _end : null,
            // The sides clip; the shadow may fall past the row's bottom.
            child: ClipRect(
              clipper: const _SideClip(),
              child: AnimatedBuilder(
                animation: _x,
                child: child,
                builder: (context, child) {
                  final x = _x.value, a = x.abs();
                  final p = (a / _reveal).clamp(0.0, 1.0);
                  final lift = (a / 22).clamp(0.0, 1.0);
                  final ready = !_x.isAnimating && a == _reveal;
                  final corner = Radius.circular(24 * lift);
                  Widget action(bool skip) => Positioned(
                    left: skip ? 0 : null,
                    right: skip ? null : 0,
                    top: 4,
                    bottom: 4,
                    width: _reveal,
                    child: IgnorePointer(
                      ignoring: !ready,
                      child: _Reveal(
                        icon: skip
                            ? Icons.skip_next_rounded
                            : Icons.edit_rounded,
                        label: skip ? 'Skip' : 'Edit',
                        left: skip,
                        grown: still ? 1 : p,
                        shown: still ? 1 : ((a - 18) / 42).clamp(0.0, 1.0),
                        large: large,
                        onTap: () {
                          _close();
                          skip ? widget.onSkip() : widget.onEdit();
                        },
                      ),
                    ),
                  );
                  return Stack(
                    children: [
                      if (x > 0) action(true),
                      if (x < 0) action(false),
                      Transform.translate(
                        offset: Offset(x, 0),
                        child: DecoratedBox(
                          decoration: a == 0
                              ? const BoxDecoration()
                              : BoxDecoration(
                                  color: surface,
                                  border: Border.all(color: rim),
                                  borderRadius: x > 0
                                      ? BorderRadius.horizontal(left: corner)
                                      : BorderRadius.horizontal(right: corner),
                                  boxShadow: [
                                    if (!still)
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: (dark ? .68 : .19) * lift,
                                        ),
                                        offset: const Offset(0, 1),
                                        // CSS blur 4 (sigma 2).
                                        blurRadius: 2.6,
                                      ),
                                  ],
                                ),
                          child: child,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Clips a swipe row at its sides only, so its surface never reaches past
/// the screen edge but its shadow can fall below.
class _SideClip extends CustomClipper<Rect> {
  const _SideClip();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -8, size.width, size.height + 8);

  @override
  bool shouldReclip(_SideClip old) => false;
}

/// The offset of the [_SwipeRow] around a habit's content, for the parts
/// that move or fade differently from the surface.
class _SwipeScope extends InheritedWidget {
  final Animation<double> x;
  const _SwipeScope({required this.x, required super.child});

  static Animation<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SwipeScope>()?.x;

  @override
  bool updateShouldNotify(_SwipeScope old) => old.x != x;
}

/// A habit's content inside a swipe: on Edit it trails the surface (64 of
/// 84) so the name stays in view. With [mask] (large text or a narrow
/// screen), on Skip its end fades out before it reaches the screen edge.
class _SwipeShift extends StatelessWidget {
  final bool mask;
  final Widget child;
  const _SwipeShift({required this.mask, required this.child});

  @override
  Widget build(BuildContext context) {
    final x = _SwipeScope.of(context);
    if (x == null) return child;
    return AnimatedBuilder(
      animation: x,
      child: child,
      builder: (context, child) {
        final v = x.value;
        final moved = Transform.translate(
          offset: Offset(v < 0 ? -v * .24 : 0, 0),
          child: child,
        );
        if (!mask) return moved;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) {
            if (v <= 8) {
              return const LinearGradient(
                colors: [Colors.black, Colors.black],
              ).createShader(r);
            }
            final w = r.width;
            return LinearGradient(
              colors: const [Colors.black, Colors.transparent],
              stops: [
                ((w - v - 8) / w).clamp(0.0, 1.0),
                ((w - v + 8) / w).clamp(0.0, 1.0),
              ],
            ).createShader(r);
          },
          child: moved,
        );
      },
    );
  }
}

/// A habit's streak and tick inside a swipe: they fade out between 8 and 48
/// so they never cross the screen edge.
class _SwipeFade extends StatelessWidget {
  final Widget child;
  const _SwipeFade({required this.child});

  @override
  Widget build(BuildContext context) {
    final x = _SwipeScope.of(context);
    if (x == null) return child;
    return AnimatedBuilder(
      animation: x,
      child: child,
      builder: (context, child) => Opacity(
        opacity: 1 - ((x.value.abs() - 8) / 40).clamp(0.0, 1.0),
        child: child,
      ),
    );
  }
}

/// The action a swipe reveals beside a row, Skip or Edit: a 72 pill in the
/// accent that grows from 55% from the screen edge ([grown] 0 to 1), 3 from
/// it, and a label centred in the 84 the row opens, that fades in
/// ([shown]). Its whole 84 is the tap target.
class _Reveal extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool left, large;
  final double grown, shown;
  final VoidCallback onTap;
  const _Reveal({
    required this.icon,
    required this.label,
    required this.left,
    required this.grown,
    required this.shown,
    required this.large,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF0A0A0A) : const Color(0xFFF2F2F7);
    final edge = left ? Alignment.centerLeft : Alignment.centerRight;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: edge,
              child: Padding(
                padding: EdgeInsets.only(
                  left: left ? 3 : 0,
                  right: left ? 0 : 3,
                ),
                child: Transform(
                  alignment: edge,
                  transform: Matrix4.diagonal3Values(.55 + .45 * grown, 1, 1),
                  child: Container(
                    width: 72,
                    height: large ? 68 : 60,
                    decoration: BoxDecoration(
                      color: Color.lerp(base, t.accent, dark ? .26 : .22),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(left ? -3 : 3, 0),
              child: Opacity(
                opacity: shown,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 23, color: t.accent),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.16,
                        fontWeight: FontWeight.w600,
                        color: t.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The panel an open habit's name opens: its name with Close, then Skip,
/// the big Complete tick (Scan tag on a tag habit) and Edit. Large text
/// stacks them.
class _RowPanel extends StatelessWidget {
  final String name;
  final bool nfc;
  const _RowPanel({required this.name, required this.nfc});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final stack = MediaQuery.textScalerOf(context).scale(16) >= 16 * 1.3;
    void pick(_RowAction a) => Navigator.of(context).pop(a);
    Widget action(_RowAction a, Widget mark, String label) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: () => pick(a),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
          child: Flex(
            direction: stack ? Axis.horizontal : Axis.vertical,
            mainAxisSize: stack ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              mark,
              SizedBox(width: stack ? 8 : 0, height: stack ? 0 : 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: t.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final big = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(shape: BoxShape.circle, color: t.accent),
      alignment: Alignment.center,
      child: CustomPaint(
        size: const Size.square(34),
        painter: _TickMark(t.onAccent),
      ),
    );
    final actions = [
      action(
        _RowAction.skip,
        Icon(Icons.skip_next_rounded, size: 23, color: t.accent),
        'Skip',
      ),
      action(_RowAction.complete, big, nfc ? 'Scan tag' : 'Complete'),
      action(
        _RowAction.edit,
        Icon(Icons.edit_rounded, size: 23, color: t.accent),
        'Edit',
      ),
    ];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Close',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: 48,
                        minWidth: 48,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: t.accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (stack)
              ...actions
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: actions,
              ),
          ],
        ),
      ),
    );
  }
}

/// The one-time line above the list for people who knew the old swipe.
class _RowHintLine extends StatelessWidget {
  final VoidCallback onDismiss;
  const _RowHintLine({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Start on the name. Swipe right for Skip, left for Edit.',
              style: TextStyle(fontSize: 13, height: 18 / 13, color: t.muted),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Got it',
            excludeSemantics: true,
            child: Pressable(
              onTap: onDismiss,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                alignment: Alignment.center,
                child: Text(
                  'Got it',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: t.accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A habit's streak on its row: a small flame and the days.
class _RowStreak extends StatelessWidget {
  final int days;
  const _RowStreak(this.days);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$days day streak',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: 16,
            color: AppColors.streakOf(context),
          ),
          const SizedBox(width: 3),
          Text(
            '$days',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontSize: 14,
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

/// 12 dots flying out of the tick and fading, in the accent.
class _BurstPainter extends CustomPainter {
  final double t;
  final Color color;
  const _BurstPainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final d = 36 * Curves.easeOut.transform(t);
    final r = 3.2 * (1 - 0.7 * t);
    final paint = Paint()..color = color.withValues(alpha: 1 - t);
    for (var k = 0; k < 12; k++) {
      final angle = k / 12 * 2 * math.pi;
      canvas.drawCircle(
        Offset(math.cos(angle) * d, math.sin(angle) * d),
        r,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t || old.color != color;
}

/// The tick in a 48 px tap area: 32 px, an accent outline and mark while
/// open, filled with the accent once done. [busy] shows a 24 px spinner.
class _Tick extends StatelessWidget {
  final bool filled;
  final bool busy;
  final double scale;
  const _Tick({required this.filled, required this.busy, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return SizedBox.square(
      dimension: 48,
      child: Center(
        child: AnimatedSwitcher(
          duration: GlassMotion.of(context, GlassMotion.fast),
          child: busy
              ? SizedBox.square(
                  key: const ValueKey('busy'),
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: t.accent,
                    backgroundColor: t.separator,
                  ),
                )
              : Transform.scale(
                  key: ValueKey(filled),
                  scale: scale,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? t.accent : null,
                      border: Border.all(color: t.accent, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: CustomPaint(
                      size: const Size.square(23),
                      painter: _TickMark(filled ? t.onAccent : t.accent),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// The tick's mark: M5 12 l5 5 9-10 on a 24 grid, stroke 2 at 18 px.
class _TickMark extends CustomPainter {
  final Color color;
  const _TickMark(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24;
    canvas.drawPath(
      Path()
        ..moveTo(5 * u, 12 * u)
        ..lineTo(10 * u, 17 * u)
        ..lineTo(19 * u, 7 * u),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.67 * u
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickMark old) => old.color != color;
}

/// The outlined tick of an open habit. On a tag habit it opens the tag
/// sheet.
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
    // Its own node, so screen readers (and Android's Robo) reach the tick
    // apart from the row, whose tap opens the habit.
    return Semantics(
      container: true,
      button: true,
      label: busy
          ? 'Saving $name'
          : nfc
          ? 'Choose check-in for $name'
          : 'Check in $name',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _Tick(filled: false, busy: busy),
      ),
    );
  }
}

/// The filled tick of a done habit. Tappable only when the check-in can be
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
    return Semantics(
      container: true,
      button: onTap != null,
      label: onTap != null ? 'Done. Undo $name' : 'Done',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _Tick(filled: true, busy: busy, scale: scale),
      ),
    );
  }
}

/// "Read 10 pages done" with Undo, for 5 seconds after a manual check-in. A
/// thin accent line along the bottom runs down over those 5 seconds (it
/// holds still under Reduce Motion).
class _UndoBar extends StatelessWidget {
  final String name;
  final VoidCallback onUndo;
  const _UndoBar({required this.name, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    const radius = BorderRadius.all(Radius.circular(22));
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.4 : 0.13),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Glass(
          blur: true,
          strong: true,
          radius: radius,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 3, 16, 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$name done',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Its own node, apart from the bar's "done" message.
                    Semantics(
                      container: true,
                      button: true,
                      label: 'Undo',
                      onTap: onUndo,
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onUndo,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: 48,
                            minWidth: 48,
                          ),
                          child: Center(
                            child: Text(
                              'Undo',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: t.accent,
                                decoration: TextDecoration.underline,
                                decorationColor: t.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 3,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 1, end: 0),
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(seconds: 5),
                  builder: (_, v, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: MediaQuery.of(context).disableAnimations
                        ? 1
                        : v,
                    child: ColoredBox(color: t.accent),
                  ),
                ),
              ),
            ],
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
    final ink = theme.colorScheme.onSurface;
    final base = theme.colorScheme.surface;
    final on = isToday ? selected == null : selected == day;
    // Today keeps its accent while a past day is picked.
    final mark = on ? ink : (isToday ? t.accent : null);
    final tile = MediaQuery.textScalerOf(context).scale(14) >= 14 * 1.3
        ? 36.0
        : 32.0;
    final date = _dateCaption(day);
    final name = isToday ? 'Today, $date' : date;
    return Semantics(
      button: true,
      selected: on,
      label: perfect ? '$name, a perfect day' : name,
      excludeSemantics: true,
      child: Pressable(
        onTap: () => onPick(day, isToday: isToday),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // One line each, shrunk to fit narrow cells or large text.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    isToday
                        ? 'Today'
                        : _weekdayNames[day.weekday - 1].substring(0, 3),
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      height: 1.2,
                      fontWeight: mark == null
                          ? FontWeight.w600
                          : FontWeight.w800,
                      color: mark ?? t.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedContainer(
                  duration: GlassMotion.of(context, GlassMotion.fast),
                  curve: GlassMotion.curve,
                  width: tile,
                  height: tile,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? ink : ink.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${day.day}',
                      maxLines: 1,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontSize: 14,
                        height: 1,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: on ? base : (isToday ? t.accent : ink),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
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
              'You choose these. Swipe a habit right, or tap its name, when '
                  'you know you won’t do it today — it won’t break your streak '
                  'or charge you. Limited to a monthly allowance.',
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

/// The plus on every Add habit. Swap it here (for the sloth, say) and the
/// pill, the empty page's header and its text button all follow.
Widget _addIcon(Color color) => Icon(Icons.add_rounded, size: 25, color: color);

/// What screen readers hear on every Add habit: one name, then how many more
/// the plan allows when that is known. At the limit it still opens New
/// habit, which offers the upgrade.
String _addLabel(int count, BuffersController buffers) {
  final max = buffers.habitsMax;
  final plan = tierLabel(buffers.tier ?? '');
  final left = max == null ? null : max - count;
  if (left == null || plan.isEmpty) return 'Add habit';
  return left > 0
      ? 'Add habit. $left more on $plan'
      : 'Add habit. You have used all $max on $plan';
}

/// Add habit, option E: an accent pill centred above the tab bar. It slides
/// away ([shown] false) while Today scrolls down and comes back on the way up
/// or at either end. Hidden, it takes no taps and is not read out.
class _AddHabitPill extends StatelessWidget {
  final String label;
  final bool shown;
  final VoidCallback onTap;
  const _AddHabitPill({
    required this.label,
    required this.shown,
    required this.onTap,
  });

  static const _minHeight = 52.0;

  static TextStyle _style(BuildContext context) => Theme.of(context)
      .textTheme
      .bodyLarge!
      .copyWith(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700);

  /// The pill's height at the current text size: Undo sits 12 above it and
  /// the list keeps this much room, shown or not.
  static double heightOf(BuildContext context) {
    final text = TextPainter(
      text: TextSpan(text: 'Add a habit', style: _style(context)),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final height = math.max(_minHeight, math.max(25.0, text.height) + 20);
    text.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    // Reduce motion: the pill comes and goes without sliding or fading.
    final still = MediaQuery.of(context).disableAnimations;
    final duration = still ? Duration.zero : const Duration(milliseconds: 180);
    return IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(
        excluding: !shown,
        child: AnimatedSlide(
          offset: Offset(0, shown ? 0 : 10 / heightOf(context)),
          duration: duration,
          curve: GlassMotion.curve,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: duration,
            curve: GlassMotion.curve,
            child: Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              child: Pressable(
                scale: 0.97,
                onTap: () {
                  HapticFeedback.lightImpact();
                  onTap();
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: _minHeight),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 14,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _addIcon(t.onAccent),
                      const SizedBox(width: 6),
                      Text(
                        'Add a habit',
                        maxLines: 1,
                        style: _style(context).copyWith(color: t.onAccent),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A plain accent plus (or the plus and "Add a habit") with a 48 tap area,
/// as on the empty page.
class _QuietAdd extends StatelessWidget {
  final String label;
  final bool text;
  final VoidCallback onTap;
  const _QuietAdd({
    required this.label,
    required this.onTap,
    this.text = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _addIcon(t.accent),
              if (text) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Add a habit',
                    style: _AddHabitPill._style(
                      context,
                    ).copyWith(color: t.accent),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The empty page's header, option F: a compact Today pinned under the
/// status bar, with the inbox and a quiet plus.
class _QuietHeader extends SliverPersistentHeaderDelegate {
  final double top;
  final String label;
  final VoidCallback onAdd;
  const _QuietHeader({
    required this.top,
    required this.label,
    required this.onAdd,
  });

  static const _height = 52.0;

  @override
  double get minExtent => top + _height;

  @override
  double get maxExtent => top + _height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.strongFill,
            border: Border(bottom: BorderSide(color: t.edge)),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, top + 2, 10, 2),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Today',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 21,
                          letterSpacing: -0.7,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
                const InboxBell(),
                const SizedBox(width: 5),
                _QuietAdd(label: label, onTap: onAdd),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_QuietHeader old) =>
      old.top != top || old.label != label || old.onAdd != onAdd;
}

/// Today with no habits yet, option F: 3 habit pictures fanned out, the
/// welcome, and a quiet Add a habit.
class _EmptyState extends StatelessWidget {
  final String label;
  final VoidCallback onCreate;
  const _EmptyState({required this.label, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final followsPhone = context.watch<SessionController>().followPhoneTimezone;
    final base = theme.brightness == Brightness.dark
        ? const Color(0xFF0A0A0A)
        : const Color(0xFFF2F2F7);
    // Left to right: tilted -7°, lifted 6 and tilted 6°, tilted 15°; each
    // overlaps the last by 15 and sits on top of it.
    Widget card(int i, String key, double degrees, double lift) => Positioned(
      left: i * 47.0,
      top: 6 - lift,
      child: Transform.rotate(
        angle: degrees * math.pi / 180,
        child: Container(
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: base, width: 3),
          ),
          child: HabitArt(key, size: 56, radius: 12),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Glass(
        radius: const BorderRadius.all(Radius.circular(24)),
        padding: const EdgeInsets.fromLTRB(14, 22, 14, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 156,
              height: 74,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  card(0, 'run', -7, 0),
                  card(1, 'read', 6, 6),
                  card(2, 'water', 15, 0),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(
                'Make your first habit',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  letterSpacing: -0.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              followsPhone
                  ? 'Choose what to do and on which days. Your timezone '
                        'already follows your phone.'
                  : 'Choose what to do and on which days.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                color: t.muted,
              ),
            ),
            const SizedBox(height: 12),
            _QuietAdd(label: label, text: true, onTap: onCreate),
          ],
        ),
      ),
    );
  }
}

/// Reports its child's size after each layout that changes it, so Today can
/// keep room for the Undo bar however its text wraps.
class _SizeReport extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onSize;
  const _SizeReport({super.key, required this.onSize, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReport(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderSizeReport render) =>
      render.onSize = onSize;
}

class _RenderSizeReport extends RenderProxyBox {
  ValueChanged<Size> onSize;
  Size? _last;
  _RenderSizeReport(this.onSize);

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    _last = size;
    final report = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(report));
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
