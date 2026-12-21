import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import 'visit_card.dart';
import 'visit_controller.dart';
import 'visit_streak.dart';

/// Opens the visit streak sheet: the current run, the best, and the last 7
/// days. Habit streaks are not shown here.
Future<void> showVisitSheet(BuildContext context) {
  HapticFeedback.selectionClick();
  final visits = context.read<VisitController>();
  visits.refresh();
  return showGlassSheet<void>(
    context,
    (ctx) => ListenableBuilder(
      listenable: visits,
      builder: (ctx, _) => VisitSheet(streak: visits.streak, best: visits.best),
    ),
  );
}

class VisitSheet extends StatelessWidget {
  final VisitStreak? streak;
  final int best;
  const VisitSheet({super.key, required this.streak, required this.best});

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final ink = theme.colorScheme.onSurface;
    final s = streak;
    final body = TextStyle(fontSize: 15, height: 1.4, color: ink);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(alignment: Alignment.centerLeft, child: VisitLegend()),
            const SizedBox(height: 8),
            Text(
              visitDays(s?.current ?? 0),
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: ink,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(child: Text('Best visit streak', style: body)),
                  Text(
                    visitDays(best),
                    style: body.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.separator),
            const SizedBox(height: 12),
            Text('Last 7 days', style: body),
            const SizedBox(height: 8),
            if (s != null)
              Row(
                children: [
                  for (final (i, (day, ticked)) in s.last7Days.indexed)
                    Expanded(
                      child: _Day(
                        label: i == 6 ? 'Today' : _days[day.weekday - 1],
                        today: i == 6,
                        ticked: ticked,
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Text('Ticks show the current run only.', style: body),
            const SizedBox(height: 10),
            Text(
              'Open LazyTax each day. After a day away, your next visit '
              'starts at 1.',
              style: body,
            ),
            const SizedBox(height: 10),
            Text(
              'Freezes, skips and vacation only protect habits.',
              style: body,
            ),
            const SizedBox(height: 20),
            GlassButton(
              label: 'Done',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _Day extends StatelessWidget {
  final String label;
  final bool today;
  final bool ticked;
  const _Day({required this.label, required this.today, required this.ticked});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: '$label, ${ticked ? 'visited' : 'not in this run'}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: today ? FontWeight.w700 : FontWeight.w400,
              color: ink,
            ),
          ),
          const SizedBox(height: 6),
          // Today's tick wears a ring outside it, with a gap of paper.
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: ticked && today
                ? BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: t.accent, width: 1.5),
                  )
                : null,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ticked ? t.accent : null,
              ),
              child: ticked
                  ? Icon(Icons.check_rounded, size: 18, color: t.onAccent)
                  : Text('·', style: TextStyle(fontSize: 16, color: ink)),
            ),
          ),
        ],
      ),
    );
  }
}
