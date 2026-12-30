import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:provider/provider.dart';

import '../../config/stakes_feature.dart';
import '../../core/problem.dart';
import '../../theme/app_theme.dart';
import '../../theme/glass.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import '../settings/timezone_picker.dart';
import '../subscription/upgrade_sheet.dart';
import 'vacation_controller.dart';
import 'vacation_list_view.dart';

/// M7, schedule a vacation window on one page: a summary of what pausing
/// means, an inline calendar (tap the first day, then the last; formatted to
/// zinc's `dd-MM-yyyy` by the controller), and the timezone, defaulting to
/// the device's (reusing Settings' [TimezonePicker]). Pops `true` on success.
/// Reads its [VacationController] from the provider supplied by the list.
class VacationCreateView extends StatefulWidget {
  const VacationCreateView({super.key});

  @override
  State<VacationCreateView> createState() => _VacationCreateViewState();
}

class _VacationCreateViewState extends State<VacationCreateView> {
  DateTime? _start;
  DateTime? _end;
  String? _timezone;
  List<String> _timezones = const [];

  bool _loadingTz = true;
  bool _submitting = false;

  /// The last failed save, shown as a card at the top.
  Problem? _error;

  /// What is wrong with the dates, in our words, under the calendar.
  String? _datesError;

  @override
  void initState() {
    super.initState();
    _loadTimezones();
  }

  Future<void> _loadTimezones() async {
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      final all = await FlutterTimezone.getAvailableTimezones();
      if (!mounted) return;
      setState(() {
        _timezone = local.identifier;
        _timezones = all.map((t) => t.identifier).toList()..sort();
        _loadingTz = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _timezone = 'UTC';
        _timezones = const ['UTC'];
        _loadingTz = false;
      });
    }
  }

  Future<void> _pickTimezone() async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            TimezonePicker(timezones: _timezones, selected: _timezone),
      ),
    );
    if (picked != null && mounted) setState(() => _timezone = picked);
  }

  /// Tap the first day, then the last. A tap before the first day moves it;
  /// a tap once both are set starts again.
  void _tapDay(DateTime d) => setState(() {
    final start = _start;
    if (start == null || _end != null || d.isBefore(start)) {
      _start = d;
      _end = null;
    } else {
      _end = d;
    }
    _error = null;
    _datesError = null;
  });

  Future<void> _submit() async {
    final start = _start;
    final end = _end;
    final tz = _timezone;
    if (start == null || end == null || tz == null) return;
    if (start.isAfter(end)) {
      setState(
        () => _datesError = 'The last day must be on or after the first.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
      _datesError = null;
    });

    final controller = context.read<VacationController>();
    final res = await controller.create(start: start, end: end, timezone: tz);
    if (!mounted) return;
    switch (res) {
      case Ok():
        Navigator.of(context).pop(true);
      case Err(:final problem) when _isYearlyLimit(problem):
        setState(() => _submitting = false);
        await showUpgradeSheet(
          context,
          limit: PlanLimit.vacations,
          title: 'No vacations left this year',
          message: 'You have used all the vacations your plan gives this year.',
        );
      case Err(:final problem) when problem.errors?.isNotEmpty ?? false:
        // zinc names the dates (an overlap, or out of order): mark them.
        setState(() {
          _submitting = false;
          _datesError =
              'These dates won’t work. They may overlap another vacation.';
        });
      case Err(:final problem):
        setState(() {
          _submitting = false;
          _error = problem;
        });
    }
  }

  /// zinc's yearly-count refusal. The length refusal (too many days) shows
  /// as a card instead.
  bool _isYearlyLimit(Problem p) =>
      p.code == 'tier_insufficient' &&
      p.data?['limitKey'] != 'ent.vacation.days.max';

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        _start != null && _end != null && _timezone != null && !_submitting;
    final maxDays = context.watch<VacationController>().maxDays;
    return GlassPage(
      title: 'Schedule vacation',
      dock: _loadingTz
          ? null
          : GlassButton(
              label: 'Schedule vacation',
              busy: _submitting,
              onPressed: canSubmit ? _submit : null,
            ),
      children: _loadingTz
          ? const [SizedBox(height: 320, child: AppLoader())]
          : [
              if (_error case final error?)
                ErrorCard(
                  problem: error,
                  screen: 'vacation_create',
                  doing: 'schedule the vacation',
                  thing: 'vacation',
                  onRetry: _submit,
                  onDismiss: () => setState(() => _error = null),
                ),
              const SizedBox(height: 8),
              _Summary(start: _start, end: _end),
              GlassHeading('Dates'),
              Glass(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: RangeCalendar(
                  start: _start,
                  end: _end,
                  maxDays: maxDays,
                  onTap: _tapDay,
                ),
              ),
              GlassFooter(
                [
                  _start != null && _end == null
                      ? 'Now tap the last day.'
                      : 'Tap the first day, then the last.',
                  if (maxDays != null)
                    'Your plan allows up to $maxDays days per vacation, '
                        'so later days are greyed out.',
                ].join(' '),
              ),
              if (_datesError case final line?) _DatesError(line),
              GlassSection(
                title: 'Timezone',
                children: [
                  GlassRow(
                    leading: const Icon(Icons.public_rounded),
                    title: timezoneLabel(_timezone ?? 'UTC'),
                    subtitle: 'Dates start and end at midnight here',
                    onTap: _pickTimezone,
                  ),
                ],
              ),
            ],
    );
  }
}

String timezoneLabel(String id) => id.split('/').last.replaceAll('_', ' ');

/// What the chosen dates mean, like Today's Next up card.
class _Summary extends StatelessWidget {
  final DateTime? start;
  final DateTime? end;
  const _Summary({required this.start, required this.end});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final s = start, e = end;
    final (tag, title, body) = switch ((s, e)) {
      (final s?, final e?) => (
        daysLabel(e.difference(s).inDays + 1),
        dateRange(s, e, weekday: true),
        'Every habit pauses. '
            '${StakesScope.on(context) ? 'Nothing is missed or charged.' : NoStakeWords.vacationPause} '
            'Habits resume ${longDate(e.add(const Duration(days: 1)))}.',
      ),
      (final s?, null) => (
        'Starts ${longDate(s)}',
        'Choose the last day',
        'Every habit pauses from the first day to the last.',
      ),
      _ => (
        'New vacation',
        'Choose your dates',
        StakesScope.on(context)
            ? 'Every habit pauses. Nothing is missed or charged while you’re away.'
            : 'Every habit pauses. ${NoStakeWords.vacationPause}',
      ),
    };
    return Glass(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tag,
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.vacation,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.pause_circle_outline_rounded,
                size: 16,
                color: t.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(color: t.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A month grid for picking a date range from today on, Monday first.
class RangeCalendar extends StatefulWidget {
  final DateTime? start;
  final DateTime? end;

  /// The longest range, in days, both ends included. Null for no limit.
  final int? maxDays;
  final ValueChanged<DateTime> onTap;
  const RangeCalendar({
    super.key,
    required this.start,
    required this.end,
    required this.onTap,
    this.maxDays,
  });

  @override
  State<RangeCalendar> createState() => _RangeCalendarState();
}

class _RangeCalendarState extends State<RangeCalendar> {
  static const _monthNames = [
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

  late final DateTime _today = () {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }();
  late DateTime _month = DateTime(
    (widget.start ?? _today).year,
    (widget.start ?? _today).month,
  );

  bool get _canGoBack => _month.isAfter(DateTime(_today.year, _today.month));

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final lead = DateTime(_month.year, _month.month).weekday - 1;
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final s = widget.start, e = widget.end;
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_monthNames[_month.month - 1]} ${_month.year}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Previous month',
              onPressed: _canGoBack ? () => _shift(-1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
              color: t.accent,
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
              color: t.accent,
            ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.1,
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Center(
                child: Text(
                  d,
                  style: theme.textTheme.labelMedium?.copyWith(color: t.muted),
                ),
              ),
            for (var i = 0; i < lead; i++) const SizedBox.shrink(),
            for (var day = 1; day <= count; day++)
              _cell(context, DateTime(_month.year, _month.month, day), s, e),
          ],
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime d, DateTime? s, DateTime? e) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final max = widget.maxDays;
    // While choosing the last day, days past the plan's length are off.
    final tooFar =
        s != null &&
        e == null &&
        max != null &&
        d.difference(s).inDays + 1 > max;
    final past = d.isBefore(_today) || tooFar;
    final isStart = s != null && DateUtils.isSameDay(d, s);
    final isEnd = e != null && DateUtils.isSameDay(d, e);
    final inside = s != null && e != null && !d.isBefore(s) && !d.isAfter(e);
    final edge = isStart || isEnd;
    final today = DateUtils.isSameDay(d, _today);
    final band = inside && !(isStart && isEnd)
        ? BoxDecoration(
            color: t.accent.withValues(alpha: 0.18),
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(isStart || d.weekday == 1 ? 20 : 0),
              right: Radius.circular(isEnd || d.weekday == 7 ? 20 : 0),
            ),
          )
        : null;
    return Semantics(
      button: !past,
      selected: edge,
      label: '${d.day} ${_monthNames[d.month - 1]}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: past ? null : () => widget.onTap(d),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: DecoratedBox(
            decoration: band ?? const BoxDecoration(),
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: edge ? t.accent : null,
                  border: today && !edge
                      ? Border.all(color: t.accent, width: 1.2)
                      : null,
                ),
                child: Text(
                  '${d.day}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: edge
                        ? t.onAccent
                        : past
                        ? t.muted.withValues(alpha: 0.45)
                        : null,
                    fontWeight: edge ? FontWeight.w700 : null,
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

/// What is wrong with the dates, in red under the calendar.
class _DatesError extends StatelessWidget {
  final String text;
  const _DatesError(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
    child: Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
          fontSize: 14,
        ),
      ),
    ),
  );
}
