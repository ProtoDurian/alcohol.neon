import 'package:flutter/material.dart';

import '../../generated/zinc/models/plan_res.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/paper_button.dart';
import 'billing_widgets.dart';
import 'plan_picker_view.dart';
import 'subscription_controller.dart';
import 'subscription_view.dart';
import 'tier.dart';

/// The plan limits that can stop the user.
enum PlanLimit { habits, skips, vacations, vacationLength, strava }

/// What [next] gives for [limit], such as "Pro gives you 5 each month.".
/// Null when it gives no more than [current].
String? upgradeLine(PlanLimit limit, PlanRes? current, PlanRes next) {
  final name = tierLabel(next.key ?? '');
  switch (limit) {
    case PlanLimit.habits:
      if (next.habitsUnlimited || next.habitsMax == null) {
        return '$name gives you unlimited habits.';
      }
      final n = next.habitsMax!;
      if (current?.habitsMax case final have? when n <= have) return null;
      return '$name gives you $n.';
    case PlanLimit.skips:
      final n = next.skipsMonthly;
      if (current != null && n <= current.skipsMonthly) return null;
      return '$name gives you $n each month.';
    case PlanLimit.vacations:
      final n = next.vacationWindowsYearly;
      if (current != null && n <= current.vacationWindowsYearly) return null;
      final days = next.vacationMaxDays;
      return '$name gives you $n a year'
          '${days == null ? '' : ', up to $days days each'}.';
    case PlanLimit.vacationLength:
      final days = next.vacationMaxDays;
      if (days == null) return null;
      if (current?.vacationMaxDays case final have? when days <= have) {
        return null;
      }
      return '$name allows up to $days days per vacation.';
    case PlanLimit.strava:
      return 'It comes with Pro and Ultimate.';
  }
}

/// The row of the plan comparison that [limit] is about.
String _why(PlanLimit limit) => switch (limit) {
  PlanLimit.habits => 'habits',
  PlanLimit.skips => 'skips',
  PlanLimit.vacations => 'vacations',
  PlanLimit.vacationLength => 'days',
  PlanLimit.strava => 'strava',
};

WispPose _wisp(PlanLimit limit) => switch (limit) {
  PlanLimit.habits || PlanLimit.strava => WispPose.sit,
  _ => WispPose.nap,
};

/// Tells the user they hit [limit] and, where zinc allows it, offers the
/// plans. Section 1: a small sheet over the screen they were on. On the top
/// plan, or where the app may not sell, it only says OK.
Future<void> showUpgradeSheet(
  BuildContext context, {
  required PlanLimit limit,
  required String title,
  required String message,
  String? note,
}) {
  return showGlassSheet<void>(
    context,
    (_) =>
        UpgradeSheet(limit: limit, title: title, message: message, note: note),
  );
}

class UpgradeSheet extends StatefulWidget {
  final PlanLimit limit;
  final String title;
  final String message;

  /// A line under the plan line, such as "Your new habit is saved.".
  final String? note;

  /// Test seam: when provided, the sheet renders this controller as-is.
  @visibleForTesting
  final SubscriptionController? controller;

  const UpgradeSheet({
    super.key,
    required this.limit,
    required this.title,
    required this.message,
    this.note,
    this.controller,
  });

  @override
  State<UpgradeSheet> createState() => _UpgradeSheetState();
}

class _UpgradeSheetState extends State<UpgradeSheet> {
  SubscriptionController? _controller;
  bool _owned = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller case final c?) {
      _controller = c;
      return;
    }
    _controller = subscriptionControllerFor(context)?..load();
    _owned = _controller != null;
  }

  @override
  void dispose() {
    if (_owned) _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return c == null
        ? _body(context, null)
        : ListenableBuilder(
            listenable: c,
            builder: (context, _) => _body(context, c),
          );
  }

  /// Opens the plans: Choose a plan where the app may sell, the
  /// Subscription page (Change plan) for a store plan.
  Future<void> _seePlans(SubscriptionController c) async {
    final nav = Navigator.of(context);
    final why = _why(widget.limit);
    nav.pop();
    if (c.actions.canBuy) {
      await openPlanPicker(nav.context, c, why: why);
    } else {
      await nav.push(
        MaterialPageRoute<void>(builder: (_) => const SubscriptionView()),
      );
    }
  }

  Widget _body(BuildContext context, SubscriptionController? c) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final ready = c != null && !c.loading && c.error == null;
    final next = ready ? c.nextPlan : null;
    final canUpgrade =
        ready && next != null && (c.actions.canBuy || c.actions.changePlan);
    final line = canUpgrade ? upgradeLine(widget.limit, c.plan, next) : null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WispPicture(_wisp(widget.limit), height: 172),
            const SizedBox(height: 8),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, fontSize: 17),
            ),
            if (line != null) ...[
              const SizedBox(height: 8),
              Text(
                line,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: t.accent,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (widget.note != null) ...[
              const SizedBox(height: 8),
              Text(
                widget.note!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
              ),
            ],
            const SizedBox(height: 16),
            if (c != null && c.loading)
              const PaperButton(label: 'See plans', onPressed: null, busy: true)
            else if (canUpgrade) ...[
              PaperButton(label: 'See plans', onPressed: () => _seePlans(c)),
              BillingTextButton(
                'Not now',
                onPressed: () => Navigator.pop(context),
              ),
            ] else
              PaperButton(label: 'OK', onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
  }
}
