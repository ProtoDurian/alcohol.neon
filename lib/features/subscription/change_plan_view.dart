import 'package:flutter/material.dart';

import '../../generated/zinc/models/downgrade_preview_res.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_widgets.dart';
import 'plan_perks.dart';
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
      final t = GlassTokens.of(context);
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
          _Hero(
            lead: _up
                ? 'More room. Same streaks.'
                : 'You keep $from until ${day == null ? 'your next renewal' : dayMonth(day)}.',
            wisp: _up ? WispPose.hello : WispPose.sit,
          ),
          _TwoPlans(from: widget.from, to: widget.to),
          if (_up)
            GlassSection(
              children: [
                GlassRow(
                  leading: Icon(Icons.schedule_rounded, color: t.muted),
                  title: 'Starts right away',
                  subtitle: '${c.company} shows today’s charge before you pay',
                ),
              ],
            )
          else if (over || loseFreezes)
            GlassSection(
              title: 'What changes',
              children: [
                if (over)
                  GlassRow(
                    leading: Icon(Icons.task_alt_rounded, color: t.muted),
                    title: 'You can keep ${_preview!.habitsMax} habits',
                    subtitle:
                        'You have ${_preview!.habits!.length}. You choose '
                        'which ones.',
                  ),
                if (loseFreezes)
                  GlassRow(
                    leading: Icon(Icons.ac_unit_rounded, color: t.muted),
                    title:
                        'You can hold $freezeCap '
                        'freeze${freezeCap == 1 ? '' : 's'}',
                    subtitle:
                        'You have $_freezes. You lose ${_freezes! - freezeCap}.',
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class _Hero extends StatelessWidget {
  final String lead;
  final WispPose wisp;
  const _Hero({required this.lead, required this.wisp});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return SizedBox(
      height: 104,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 16,
            bottom: -14,
            child: WispPicture(wisp, height: 124),
          ),
          Positioned(
            left: 4,
            bottom: 12,
            width: 200,
            child: Text(
              lead,
              style: TextStyle(color: t.muted, fontSize: 17, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// The current plan ("now") next to the new one, which is lit.
class _TwoPlans extends StatelessWidget {
  final PlanRes from, to;
  const _TwoPlans({required this.from, required this.to});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final pop = theme.extension<Paper>()?.pop ?? t.highlight;
    final lit = pop.withValues(alpha: 0.42);
    final rows = compareRows([from, to]);
    Widget cell(Object v, {bool on = false, double h = 37}) => Container(
      height: h,
      color: on ? lit : null,
      alignment: Alignment.center,
      child: switch (v) {
        true => Icon(Icons.check_rounded, size: 20, color: t.accent),
        false => const Text('–'),
        Widget w => w,
        _ => Text(
          '$v',
          style: TextStyle(
            fontSize: 15,
            fontWeight: on ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      },
    );
    final head = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: t.muted,
      height: 1.2,
    );
    return Glass(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(),
            1: FixedColumnWidth(86),
            2: FixedColumnWidth(86),
          },
          border: TableBorder(
            horizontalInside: BorderSide(color: t.separator, width: 0.5),
          ),
          children: [
            TableRow(
              children: [
                const SizedBox(height: 46),
                cell(
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tierLabel(from.key ?? ''), style: head),
                        Text('now', style: head.copyWith(fontSize: 12)),
                      ],
                    ),
                  ),
                  h: 46,
                ),
                cell(
                  Text(
                    tierLabel(to.key ?? ''),
                    style: head.copyWith(color: theme.colorScheme.onSurface),
                  ),
                  on: true,
                  h: 46,
                ),
              ],
            ),
            for (final r in rows)
              TableRow(
                children: [
                  Container(
                    height: 37,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 14),
                    child: Text(r.label, style: const TextStyle(fontSize: 15)),
                  ),
                  cell(r.values[0]),
                  cell(r.values[1], on: true),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
