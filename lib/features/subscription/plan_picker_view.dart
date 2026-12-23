import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_widgets.dart';
import 'plan_looks.dart';
import 'subscription_controller.dart';
import 'tier.dart';

/// Opens Choose a plan. [why] bolds the limit the person reached, such as
/// `habits`. Returns true when the plan changed.
Future<bool> openPlanPicker(
  BuildContext context,
  SubscriptionController c, {
  String? why,
}) async =>
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PlanPickerView(controller: c, why: why),
      ),
    ) ??
    false;

/// Choose a plan: Pro or Ultimate, the store's (or the web's) price next to
/// the button, and what each plan gives. Section 2 and the purchase results
/// of section 3. Nothing is charged until the store's own sheet.
class PlanPickerView extends StatefulWidget {
  final SubscriptionController controller;
  final String? why;

  /// Test seam: the banner a purchase left, such as Purchase cancelled.
  @visibleForTesting
  final PickerBanner? banner;

  /// Test seam: the plan picked first.
  @visibleForTesting
  final String? selected;

  const PlanPickerView({
    super.key,
    required this.controller,
    this.why,
    this.banner,
    this.selected,
  });

  @override
  State<PlanPickerView> createState() => _PlanPickerViewState();
}

class _PlanPickerViewState extends State<PlanPickerView> {
  String _sel = 'pro';
  late PickerBanner _banner;
  String? _email;

  SubscriptionController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _sel = widget.selected ?? _sel;
    _banner =
        widget.banner ??
        (c.status?.pendingExpired ?? false
            ? PickerBanner.noAnswer
            : PickerBanner.none);
    final auth = context.read<AuthService?>();
    auth?.claims().then((cl) {
      if (mounted) setState(() => _email = cl?.email);
    });
  }

  bool get _web => c.actions.checkoutWeb && !c.actions.checkoutStore;

  Future<void> _buy(PlanRes plan) async {
    final tier = plan.key ?? _sel;
    final shown = c.priceOf(plan);
    final end = await c.buy(tier, shownPrice: shown);
    if (!mounted) return;
    final banner = await showBillingEnd(
      context,
      c,
      end,
      tier: tier,
      retry: () => c.buy(tier, shownPrice: c.priceOf(plan)),
    );
    if (!mounted) return;
    if (banner == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _banner = banner);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      if (c.loading) {
        return const BillingMessagePage(
          wisp: WispPose.search,
          busy: true,
          title: 'Checking your plan…',
          body: 'This only takes a moment.',
        );
      }
      final paid = c.paidPlans;
      final plan =
          paid.where((p) => p.key == _sel).firstOrNull ?? paid.firstOrNull;
      return GlassPage(
        title: 'Choose a plan',
        dock: plan == null ? null : _dock(context, plan),
        children: [
          ?_bannerWidget(),
          PlanCards(
            plans: paid,
            lit: plan?.key,
            lead: 'You can keep using Free.',
            price: (p) => c.pricesLoaded || _web ? c.priceOf(p) ?? '–' : null,
            onSelect: (k) => setState(() => _sel = k),
          ),
          CompareCard(
            plans: [...c.plans.where((p) => p.priceCents == 0), ...paid],
            lit: plan?.key,
            why: widget.why,
          ),
          _AccountRow(email: _email),
        ],
      );
    },
  );

  Widget? _bannerWidget() {
    void close() => setState(() => _banner = PickerBanner.none);
    return switch (_banner) {
      PickerBanner.none => null,
      PickerBanner.cancelled => BillingBanner(
        icon: Icons.undo_rounded,
        title: 'Purchase cancelled',
        body: 'Your plan hasn’t changed.',
        onClose: close,
      ),
      PickerBanner.priceChanged => BillingBanner(
        icon: Icons.info_outline_rounded,
        title: 'The price changed',
        body: 'Check it, then tap again.',
        onClose: close,
      ),
      PickerBanner.noAnswer => BillingBanner(
        icon: Icons.schedule_rounded,
        title: 'No purchase was confirmed',
        body: 'You can try again.',
        onClose: close,
      ),
    };
  }

  Widget _dock(BuildContext context, PlanRes plan) {
    final t = GlassTokens.of(context);
    final name = tierLabel(plan.key ?? '');
    final price = c.priceOf(plan);
    final dead = price == null && (c.pricesLoaded || _web);
    final store = c.ios ? 'App Store' : 'Google Play';
    final cancel = _web
        ? 'Cancel in LazyTax billing.'
        : 'Cancel in $store subscriptions.';
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(fontSize: 15, height: 1.4);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          dead
              ? TextSpan(text: 'We can’t show the $name price right now.')
              : TextSpan(
                  children: [
                    TextSpan(text: '$name costs '),
                    TextSpan(
                      text: '${price ?? '…'} a month',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: '. It renews each month until you cancel. $cancel',
                    ),
                  ],
                ),
          textAlign: TextAlign.center,
          style: style,
        ),
        if (dead && c.showStoreErrors && c.pricesError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              c.pricesError!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.muted),
            ),
          ),
        const SizedBox(height: 10),
        if (dead)
          PaperButton(label: 'Reload prices', onPressed: c.loadPrices)
        else if (_web)
          PaperButton(
            label: c.busy ? 'Opening your browser…' : 'Continue on the web',
            busy: c.busy,
            external: !c.busy,
            onPressed: () => _buy(plan),
          )
        else
          PaperButton(
            label: c.busy
                ? 'Opening ${c.ios ? 'the App Store' : 'Google Play'}…'
                : 'Subscribe to $name',
            busy: c.busy,
            onPressed: price == null ? null : () => _buy(plan),
          ),
        if (_web && !dead)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Opens in your browser.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: t.muted),
            ),
          ),
        BillingTextButton(
          'Stay on Free',
          onPressed: () => Navigator.pop(context, false),
        ),
        LegalLinks(onRestore: () => openRestore(context, c)),
      ],
    );
  }
}

/// "LazyTax account: mei@example.com · Switch", so the person buys for the
/// right account.
class _AccountRow extends StatelessWidget {
  final String? email;
  const _AccountRow({this.email});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    if (email == null || email!.isEmpty) return const SizedBox(height: 10);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 10, 0, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'LazyTax account: $email',
              style: TextStyle(fontSize: 14, color: t.muted),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => switchAccount(context),
            child: Text(
              'Switch',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: t.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens Plans for a web plan outside the US iPhone: to read only.
Future<void> openWebPlans(BuildContext context, SubscriptionController c) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => WebPlansView(controller: c)),
    );

/// Plans, to read only, for a web plan the app can only cancel: no prices
/// and no buy button. Changing plan means cancelling first.
class WebPlansView extends StatelessWidget {
  final SubscriptionController controller;
  const WebPlansView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final mine = c.status?.planTier ?? c.status?.tier;
    return GlassPage(
      title: 'Plans',
      children: [
        PlanCards(plans: c.paidPlans, lit: mine, mine: mine),
        CompareCard(plans: c.plans, lit: mine),
        const SizedBox(height: 14),
        PlanPanel(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'You subscribed on the web',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              Text(
                'You can’t change plan here. Want another one? Cancel first. '
                'When ${tierLabel(mine ?? '')} ends, you can pick a new plan '
                'here.',
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LegalLinks(onRestore: () => openRestore(context, c)),
      ],
    );
  }
}
