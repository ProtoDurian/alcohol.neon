import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_widgets.dart';
import 'plan_perks.dart';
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
          _Hero(lead: 'You can keep using Free.'),
          Row(
            children: [
              for (final (i, p) in paid.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _PlanChoice(
                    name: tierLabel(p.key ?? ''),
                    price: c.pricesLoaded || _web ? c.priceOf(p) : '…',
                    selected: p.key == plan?.key,
                    onTap: () => setState(() => _sel = p.key ?? _sel),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _CompareTable(
            plans: [...c.plans.where((p) => p.priceCents == 0), ...paid],
            selected: plan?.key,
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

/// "You can keep using Free." with Wisp waving at the side.
class _Hero extends StatelessWidget {
  final String lead;
  const _Hero({required this.lead});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return SizedBox(
      height: 104,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(
            right: 16,
            bottom: -14,
            child: WispPicture(WispPose.hello, height: 124),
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

/// One plan to pick: its name, price and a tick.
class _PlanChoice extends StatelessWidget {
  final String name;
  final String? price;
  final bool selected;
  final VoidCallback onTap;
  const _PlanChoice({
    required this.name,
    required this.price,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final glass = theme.colorScheme.surface;
    final pop = theme.extension<Paper>()?.pop ?? t.highlight;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name, ${price ?? 'price unavailable'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: GlassMotion.of(context, GlassMotion.fast),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? t.accent : t.separator,
              width: selected ? 2.5 : 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0.3, 1],
              colors: [glass, selected ? Color.lerp(glass, pop, 0.45)! : glass],
            ),
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    price ?? 'Price unavailable',
                    style: price == null
                        ? TextStyle(
                            fontSize: 16,
                            color: t.muted,
                            fontWeight: FontWeight.w600,
                            height: 1.5,
                          )
                        : const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                            height: 1.2,
                          ),
                  ),
                  Text(
                    price == null ? ' ' : 'a month',
                    style: TextStyle(fontSize: 14, color: t.muted),
                  ),
                ],
              ),
              Positioned(
                right: -2,
                top: -2,
                child: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 24,
                  color: selected ? t.accent : t.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Free, Pro and Ultimate side by side, with the picked plan's column lit.
class _CompareTable extends StatelessWidget {
  final List<PlanRes> plans;
  final String? selected;
  final String? why;
  const _CompareTable({required this.plans, this.selected, this.why});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final pop = theme.extension<Paper>()?.pop ?? t.highlight;
    final lit = Color.lerp(Colors.transparent, pop, 0.42)!;
    final rows = compareRows(plans);
    final head = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: t.muted,
      height: 1.2,
    );
    Widget cell(Object v, int i, {bool header = false, bool bold = false}) {
      final on = plans[i].key == selected;
      final Widget child = switch (v) {
        true => Icon(Icons.check_rounded, size: 20, color: t.accent),
        false => const Text('–'),
        _ => Text(
          '$v',
          textAlign: TextAlign.center,
          style: header
              ? head.copyWith(color: on ? theme.colorScheme.onSurface : t.muted)
              : TextStyle(
                  fontSize: 15,
                  fontWeight: on || bold ? FontWeight.w700 : FontWeight.w400,
                ),
        ),
      };
      return Container(
        height: header ? 46 : 37,
        color: on ? lit : null,
        alignment: Alignment.center,
        child: child,
      );
    }

    final last = plans.length - 1;
    return Glass(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Table(
          columnWidths: {
            0: const FlexColumnWidth(),
            for (var i = 0; i < plans.length; i++)
              i + 1: FixedColumnWidth(i == last ? 76 : 60),
          },
          border: TableBorder(
            horizontalInside: BorderSide(color: t.separator, width: 0.5),
          ),
          children: [
            TableRow(
              children: [
                const SizedBox(height: 46),
                for (final (i, p) in plans.indexed)
                  cell(tierLabel(p.key ?? ''), i, header: true),
              ],
            ),
            for (final r in rows)
              TableRow(
                children: [
                  Container(
                    height: 37,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: 14),
                    child: Text(
                      r.label,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.2,
                        fontWeight: r.key == why
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  for (final (i, v) in r.values.indexed) cell(v, i),
                ],
              ),
          ],
        ),
      ),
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
