import 'package:flutter/material.dart';

import '../../generated/zinc/models/downgrade_preview_res.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_widgets.dart';
import 'freeze_policy.dart';
import 'plan_looks.dart';
import 'subscription_controller.dart';
import 'subscription_view.dart';
import 'tier.dart';

/// Opens Change plan to the other paid plan.
Future<void> openChangePlan(BuildContext context, SubscriptionController c) {
  final to = otherPlan(c);
  final from = c.planFor(c.status?.planTier);
  if (to == null || from == null) return Future.value();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ChangePlanView(controller: c, from: from, to: to),
    ),
  );
}

/// Change plan within the store that bills: going up starts now, going
/// down waits for the next renewal. Screens 5.1 and 5.2.
class ChangePlanView extends StatefulWidget {
  final SubscriptionController controller;
  final PlanRes from;
  final PlanRes to;
  const ChangePlanView({
    super.key,
    required this.controller,
    required this.from,
    required this.to,
  });

  @override
  State<ChangePlanView> createState() => _ChangePlanViewState();
}

class _ChangePlanViewState extends State<ChangePlanView> {
  DowngradePreviewRes? _preview;
  int? _freezes;

  SubscriptionController get c => widget.controller;
  bool get _up => widget.to.priceCents > widget.from.priceCents;

  @override
  void initState() {
    super.initState();
    if (!_up) {
      c.previewFor(widget.to.key ?? '').then((p) {
        if (mounted) setState(() => _preview = p);
      });
      c.freezesHeld().then((n) {
        if (mounted) setState(() => _freezes = n);
      });
    }
  }

  Future<void> _change() async {
    final tier = widget.to.key ?? '';
    final end = await c.changePlan(tier, shownPrice: c.priceOf(widget.to));
    if (!mounted) return;
    final banner = await showBillingEnd(
      context,
      c,
      end,
      tier: tier,
      retry: () => c.changePlan(tier, shownPrice: c.priceOf(widget.to)),
    );
    if (!mounted) return;
    if (banner == null) {
      await c.load();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final from = tierLabel(widget.from.key ?? '');
      final to = tierLabel(widget.to.key ?? '');
      final price = c.priceOf(widget.to);
      final store = c.ios ? 'App Store' : 'Google Play';
      final day = c.status?.renewsAt ?? c.status?.accessEndsAt;
      final over =
          _preview?.habitsMax != null &&
          (_preview?.habits?.length ?? 0) > _preview!.habitsMax!;
      final freezeCap = widget.to.freezeBase;
      final loseFreezes = !_up && _freezes != null && _freezes! > freezeCap;
      final bonus = _up && isStarterWeekly(widget.to.freezePolicy)
          ? widget.to.freezeBase - widget.from.freezeBase
          : 0;
      return GlassPage(
        title: 'Change plan',
        dock: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: _up
                        ? '$to costs '
                        : '$to starts on ${day == null ? 'your next renewal' : dayMonth(day)}. It costs ',
                  ),
                  TextSpan(
                    text: '${price ?? '…'} a month',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: _up
                        ? '. It renews each month until you cancel. Cancel in '
                              '$store subscriptions.'
                        : ' and renews each month until you cancel. Cancel in '
                              '$store subscriptions.',
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 10),
            PaperButton(
              label: c.busy
                  ? 'Opening ${c.storeName}…'
                  : _up
                  ? 'Upgrade to $to'
                  : 'Switch to $to',
              busy: c.busy,
              onPressed: price == null ? null : _change,
            ),
            BillingTextButton(
              'Keep $from',
              onPressed: () => Navigator.pop(context),
            ),
            LegalLinks(onRestore: () => openRestore(context, c)),
          ],
        ),
        children: [
          PlanCards(
            plans: c.paidPlans,
            lit: widget.to.key,
            mine: widget.from.key,
            lead: _up
                ? 'More room. Same streaks.'
                : 'You keep $from until ${day == null ? 'your next renewal' : dayMonth(day)}.',
            price: c.priceOf,
          ),
          CompareCard(plans: c.paidPlans, lit: widget.to.key),
          if (_up || over || loseFreezes) ...[
            const SizedBox(height: 12),
            PlanPanel(
              child: Column(
                children: _up
                    ? [
                        PlanFact(
                          icon: Icons.schedule_rounded,
                          title: 'Starts right away',
                          subtitle:
                              '${c.company} shows today’s charge before you pay',
                        ),
                        if (bonus > 0)
                          PlanFact(
                            icon: Icons.ac_unit_rounded,
                            title:
                                '+$bonus freeze${bonus == 1 ? '' : 's'} on your '
                                'first upgrade',
                          ),
                      ]
                    : [
                        if (over)
                          PlanFact(
                            icon: Icons.task_alt_rounded,
                            title: 'You can keep ${_preview!.habitsMax} habits',
                            subtitle:
                                'You have ${_preview!.habits!.length}. You '
                                'choose which ones.',
                          ),
                        if (loseFreezes)
                          PlanFact(
                            icon: Icons.ac_unit_rounded,
                            title:
                                'You can hold $freezeCap '
                                'freeze${freezeCap == 1 ? '' : 's'}',
                            subtitle:
                                'You have $_freezes. You lose '
                                '${_freezes! - freezeCap}.',
                          ),
                      ],
              ),
            ),
          ],
        ],
      );
    },
  );
}
