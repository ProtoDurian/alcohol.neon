import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../generated/zinc/models/plan_res.dart';
import '../../services/store_billing.dart';
import '../../services/storefront_service.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_status.dart';
import 'billing_widgets.dart';
import 'change_plan_view.dart';
import 'freeze_policy.dart';
import 'keep_habits_view.dart';
import 'plan_perks.dart';
import 'plan_picker_view.dart';
import 'subscription_controller.dart';
import 'tier.dart';

/// A [SubscriptionController] for the signed-in user, or null when signed
/// out.
SubscriptionController? subscriptionControllerFor(BuildContext context) {
  // No session above this screen (signed out): nothing to load.
  final session = context.read<SessionController?>();
  final userId = session?.userId;
  if (session == null || userId == null) return null;
  return SubscriptionController(
    repository: session.subscriptions,
    storefront: StoreStorefrontService(),
    store: RevenueCatBilling(),
    protections: session.protections,
    userId: userId,
  );
}

/// Subscription: the plan, what it includes, one notice when something
/// needs the person (a failed payment, a cancel, a booked change), and who
/// bills it. What it may offer comes from zinc's CTA for this phone and
/// storefront: the store, web checkout (US iPhone), the web billing page,
/// cancel only (a web plan outside the US iPhone), or nothing.
class SubscriptionView extends StatefulWidget {
  /// Test seam: when provided, the view renders this controller as-is (no
  /// session lookup, no load, no dispose ownership).
  @visibleForTesting
  final SubscriptionController? controller;

  const SubscriptionView({super.key, this.controller});

  @override
  State<SubscriptionView> createState() => _SubscriptionViewState();
}

class _SubscriptionViewState extends State<SubscriptionView>
    with WidgetsBindingObserver {
  SubscriptionController? _controller;
  bool _owned = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final injected = widget.controller;
    if (injected != null) {
      _controller = injected;
      return;
    }
    _controller = subscriptionControllerFor(context)?..load();
    _owned = _controller != null;
  }

  /// The store and the browser are outside the app: ask zinc again when the
  /// person comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _controller?.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_owned) _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c == null) {
      return BillingMessagePage(
        wisp: WispPose.wave,
        happy: true,
        title: 'Hello there',
        body: 'Sign in to see your plan.',
        actions: [
          PaperButton(
            label: 'Sign in',
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
        ],
      );
    }
    return ListenableBuilder(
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
        final error = c.error;
        if (error != null) {
          return GlassPage(
            title: 'Subscription',
            children: [
              GlassBanner(
                icon: Icons.cloud_off_rounded,
                title: error.title,
                body: error.detail,
                error: true,
                action: GlassTextButton(label: 'Retry', onPressed: c.load),
              ),
            ],
          );
        }
        return GlassPage(
          title: 'Subscription',
          onRefresh: c.load,
          dock: _dock(context, c),
          children: _body(context, c),
        );
      },
    );
  }

  List<Widget> _body(BuildContext context, SubscriptionController c) {
    final s = c.status!;
    final a = c.actions;
    final notice = s.notice(webLink: a.manageWeb);
    final shown = s.hasAccess ? s.tier : 'free';
    final name = tierLabel(shown);
    final plan = c.planFor(shown);
    final until = s.accessEndsAt ?? s.renewsAt;
    final paidName = tierLabel(s.planTier ?? s.tier);

    String? line;
    if (c.offline) {
      final at = s.checkedAt?.toLocal();
      line = at == null
          ? null
          : 'Last checked ${_sameDay(at) ? 'today' : longDate(at)} at '
                '${at.hour.toString().padLeft(2, '0')}:'
                '${at.minute.toString().padLeft(2, '0')}';
    } else if (notice == PlanNotice.conflict) {
      line = 'Active';
    } else if (s.hasAccess &&
        s.autoRenew &&
        s.pauseAt == null &&
        !s.downgradeBooked &&
        s.renewsAt != null) {
      line = 'Renews on ${longDate(s.renewsAt!)}';
    } else if (s.hasAccess && until != null) {
      line = 'Until ${longDate(until)}';
    }

    final status = _notice(context, c, notice, paidName, until);
    final includes = plan == null
        ? null
        : GlassSection(
            title: '$name includes',
            footer: freezeNote(plan, c.plans),
            children: [
              for (final p in [...planPerks(plan), ?freezePerk(plan)])
                GlassRow(
                  leading: Icon(
                    Icons.check_rounded,
                    color: GlassTokens.of(context).accent,
                  ),
                  title: p,
                ),
            ],
          );

    return [
      if (c.offline)
        const BillingBanner(
          icon: Icons.cloud_off_rounded,
          title: 'You’re offline',
          body: 'Connect to check your plan.',
        ),
      if (c.manageFailed)
        BillingBanner(
          icon: Icons.error_outline_rounded,
          error: true,
          title: 'We couldn’t open ${c.storeName}',
          body:
              'Open it yourself. Use the account you paid with. Choose '
              'Subscriptions, then LazyTax.',
        ),
      const SizedBox(height: 4),
      PlanCard(name: '$name plan', line: line, free: shown == 'free'),
      ?status,
      if (notice == PlanNotice.cancelled || notice == PlanNotice.changeBooked)
        ..._comingRows(context, c, until)
      else
        ?includes,
      ?_billing(context, c, notice),
    ];
  }

  static bool _sameDay(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  /// The one notice card for [notice].
  Widget? _notice(
    BuildContext context,
    SubscriptionController c,
    PlanNotice notice,
    String paidName,
    DateTime? until,
  ) {
    final s = c.status!;
    final a = c.actions;
    final day = until == null ? '' : dayMonth(until);
    final company = c.company;
    final updatePayment = PaperButton(
      label: 'Update payment method',
      external: true,
      onPressed: s.store ? c.manageStore : c.openPortal,
    );
    if (c.recovered && notice == PlanNotice.none) {
      return StatusCard(
        title: 'Payment received',
        body: '$paidName is active again.',
        wisp: WispPose.cheer,
      );
    }
    if (s.waiting) {
      return StatusCard(
        title: c.ios ? 'Waiting for approval' : 'Payment pending',
        body: c.ios
            ? 'A parent needs to say yes in Ask to Buy.'
            : 'Follow the steps in Google Play to finish.',
        wisp: WispPose.nap,
        action: PaperButton(
          label: 'Check status',
          kind: PaperButtonKind.secondary,
          busy: c.busy,
          onPressed: c.checkStatus,
        ),
      );
    }
    switch (notice) {
      case PlanNotice.none:
        return null;
      case PlanNotice.conflict:
        return StatusCard(
          warn: true,
          title: 'We found another payment',
          body: 'Please talk to us before you pay again.',
          wisp: WispPose.puzzled,
          action: PaperButton(
            label: 'Get help',
            onPressed: () => openOutside(supportUrl),
          ),
        );
      case PlanNotice.paymentFailed:
        return StatusCard(
          warn: true,
          title: 'Payment failed',
          body:
              'You can still use $paidName until $day. Update your payment '
              'method to keep it.',
          action: updatePayment,
        );
      case PlanNotice.webPaymentFailed:
        return StatusCard(
          warn: true,
          title: 'Payment failed',
          body:
              'You can still use $paidName until $day. We will try your card '
              'again.',
        );
      case PlanNotice.retrying:
        return StatusCard(
          warn: true,
          title: '$company is retrying your payment',
          body: 'You’re on Free for now. Don’t subscribe again.',
          action: updatePayment,
        );
      case PlanNotice.pauseBooked:
        return StatusCard(
          title: 'Your plan pauses on ${dayMonth(s.pauseAt!)}',
          body: 'You have $paidName until then.',
          wisp: WispPose.nap,
          action: PaperButton(
            label: 'Manage in Google Play',
            external: true,
            onPressed: c.manageStore,
          ),
        );
      case PlanNotice.paused:
        final back = s.resumeAt;
        return StatusCard(
          title: 'Your plan is paused',
          body:
              'You’re on Free${back == null ? '' : ' until ${dayMonth(back)}'}.'
              ' Google Play will try to renew then.',
          action: PaperButton(
            label: 'Manage in Google Play',
            external: true,
            onPressed: c.manageStore,
          ),
        );
      case PlanNotice.cancelled:
        final relink = s.store || a.manageWeb;
        return StatusCard(
          title: 'Cancelled',
          body: 'You have $paidName until $day. Then you go to Free.',
          wisp: WispPose.wave,
          action: relink
              ? PaperButton(
                  label: 'Turn renewal back on',
                  kind: PaperButtonKind.secondary,
                  external: true,
                  onPressed: s.store ? c.manageStore : c.openPortal,
                )
              : null,
        );
      case PlanNotice.changeBooked:
        final next = tierLabel(s.nextTier ?? '');
        final max = c.preview?.habitsMax;
        final have = c.preview?.habits?.length;
        return StatusCard(
          title: '$next starts on $day',
          body: c.habitsOver > 0 && max != null && have != null
              ? 'You have $have habits. Choose $max to keep.'
              : 'You keep $paidName until then.',
          wisp: WispPose.sit,
          action: c.habitsOver > 0
              ? PaperButton(
                  label: 'Choose habits',
                  onPressed: () => openKeepHabits(context, c),
                )
              : null,
        );
      case PlanNotice.ended:
        final end = s.endedAt;
        return StatusCard(
          title: end == null
              ? '$paidName ended'
              : '$paidName ended on ${dayMonth(end)}',
          body: 'You’re on Free.',
          wisp: WispPose.sit,
        );
      case PlanNotice.refunded || PlanNotice.revoked:
        return StatusCard(
          title: notice == PlanNotice.refunded
              ? '$company refunded your payment'
              : '$company ended your $paidName plan',
          body: 'You’re on Free now.',
          action: PaperButton(
            label: 'Get help',
            kind: PaperButtonKind.secondary,
            onPressed: () => openOutside(supportUrl),
          ),
        );
    }
  }

  /// What happens when the smaller plan starts (screens 5.3 and 6.1).
  List<Widget> _comingRows(
    BuildContext context,
    SubscriptionController c,
    DateTime? until,
  ) {
    final s = c.status!;
    final coming = c.planFor(c.comingTier);
    final now = c.planFor(s.planTier);
    final t = GlassTokens.of(context);
    final rows = <Widget>[
      if (c.habitsOver > 0 && coming?.habitsMax != null)
        GlassRow(
          leading: Icon(Icons.task_alt_rounded, color: t.muted),
          title: 'Choose ${coming!.habitsMax} habits to keep',
          subtitle: 'You have ${c.preview?.habits?.length ?? 0}',
          onTap: () => openKeepHabits(context, c),
        ),
      if (now != null && hasStrava(now) && coming != null && !hasStrava(coming))
        GlassRow(
          leading: Icon(Icons.directions_run_rounded, color: t.muted),
          title: 'Strava stops ticking habits',
          subtitle: 'You tick them yourself. Your streaks stay.',
        ),
    ];
    if (s.downgradeBooked || rows.isEmpty) return const [];
    return [
      GlassSection(
        title: until == null ? 'When it ends' : 'On ${dayMonth(until)}',
        children: rows,
      ),
    ];
  }

  /// Who bills the plan, and what the person may do about it.
  Widget? _billing(
    BuildContext context,
    SubscriptionController c,
    PlanNotice notice,
  ) {
    final s = c.status!;
    final a = c.actions;
    final t = GlassTokens.of(context);
    final restore = a.restore || s.store
        ? GlassRow(
            leading: Icon(Icons.restore_rounded, color: t.muted),
            title: 'Restore purchases',
            onTap: () => openRestore(context, c),
          )
        : null;
    final manageStore = GlassRow(
      leading: Icon(Icons.credit_card_rounded, color: t.muted),
      title: c.manageFailed ? 'Try again' : 'Manage or cancel',
      subtitle: 'Opens ${c.storeName}',
      chevron: false,
      trailing: Icon(Icons.open_in_new_rounded, size: 20, color: t.muted),
      onTap: c.manageStore,
    );
    final ended = !s.hasAccess;
    // A failed payment: the notice's button fixes it; only Restore stays.
    if (s.store && !ended && notice == PlanNotice.paymentFailed) {
      return restore == null ? null : GlassSection(children: [restore]);
    }
    if (s.store && !ended && a.manageStore) {
      final changing =
          notice == PlanNotice.changeBooked || notice == PlanNotice.cancelled;
      return GlassSection(
        title: notice == PlanNotice.cancelled
            ? null
            : 'You pay through ${c.company}',
        children: [
          if (a.changePlan && !changing && notice != PlanNotice.pauseBooked)
            GlassRow(
              leading: Icon(Icons.swap_horiz_rounded, color: t.muted),
              title: 'Change plan',
              onTap: () => openChangePlan(context, c),
            ),
          if (notice != PlanNotice.cancelled &&
              notice != PlanNotice.pauseBooked &&
              notice != PlanNotice.paymentFailed)
            manageStore,
          ?restore,
        ],
      );
    }
    if (s.source == BillingSource.web && !ended && a.manageWeb) {
      return GlassSection(
        title: notice == PlanNotice.cancelled ? null : 'You pay on the web',
        children: [
          if (notice != PlanNotice.paymentFailed &&
              notice != PlanNotice.cancelled)
            GlassRow(
              leading: Icon(Icons.credit_card_rounded, color: t.muted),
              title: 'Manage subscription',
              subtitle: 'Opens in your browser',
              chevron: false,
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 20,
                color: t.muted,
              ),
              onTap: c.opening ? null : c.openPortal,
            ),
          ?restore,
        ],
      );
    }
    if (s.source == BillingSource.web && !ended && a.cancelInApp) {
      return GlassSection(
        title: notice == PlanNotice.cancelled
            ? null
            : 'You subscribed on the web',
        children: [
          if (s.autoRenew)
            GlassRow(
              leading: Icon(
                Icons.block_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: 'Cancel subscription',
              destructive: true,
              onTap: () => _cancelWeb(context, c),
            ),
          ?restore,
        ],
      );
    }
    if (restore == null || a.canBuy) return null;
    return GlassSection(children: [restore]);
  }

  Future<void> _cancelWeb(
    BuildContext context,
    SubscriptionController c,
  ) async {
    final s = c.status!;
    final end = s.renewsAt ?? s.accessEndsAt;
    final name = tierLabel(s.planTier ?? s.tier);
    final ok = await showGlassConfirm(
      context,
      title: 'Stop automatic renewal?',
      message:
          'You keep $name${end == null ? '' : ' until ${dayMonth(end)}'}. '
          'Then you go to Free.',
      confirmLabel: 'Stop renewal',
      cancelLabel: 'Keep my plan',
    );
    if (!ok) return;
    final problem = await c.cancelWeb();
    if (problem != null && context.mounted) {
      showGlassToast(context, problem.displayMessage);
    } else {
      await c.loadPreview();
    }
  }

  Widget? _dock(BuildContext context, SubscriptionController c) {
    final s = c.status!;
    if (c.offline) {
      return PaperButton(label: 'Try again', onPressed: c.load);
    }
    if (s.hasAccess || !c.actions.canBuy || s.waiting) return null;
    if (s.state == BillingState.retrying || s.state == BillingState.paused) {
      return null;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperButton(
          label: 'See plans',
          onPressed: () => openPlanPicker(context, c),
        ),
        const SizedBox(height: 6),
        LegalLinks(onRestore: () => openRestore(context, c)),
      ],
    );
  }
}

/// The plan [c] changes to from the current one: the other paid plan.
PlanRes? otherPlan(SubscriptionController c) {
  final now = c.status?.planTier;
  for (final p in c.paidPlans) {
    if (p.key != now) return p;
  }
  return null;
}
