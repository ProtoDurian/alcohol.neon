import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../config/landscape.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../services/store_billing.dart';
import '../../services/storefront_service.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../../widgets/wisp.dart';
import 'billing_pages.dart';
import 'billing_status.dart';
import 'billing_widgets.dart' hide WispPose;
import 'billing_widgets.dart' as still show WispPose;
import 'change_plan_view.dart';
import 'freeze_policy.dart';
import 'keep_habits_view.dart';
import 'plan_looks.dart';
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
    // Read only when a price is missing: tests never set AppConfig.current.
    showStoreErrors: () => AppConfig.current.landscape == Landscape.pichu,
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
    // Wisp lies on the note: load him while the plan loads.
    Wisp.preload(WispPose.crawling).ignore();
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
        wisp: still.WispPose.wave,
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
            wisp: still.WispPose.search,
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
              ErrorPage(
                problem: error,
                screen: 'subscription',
                doing: 'open your plan',
                onRetry: c.load,
              ),
            ],
          );
        }
        return GlassPage(
          title: 'Subscription',
          onRefresh: c.load,
          dock: _dock(context, c),
          footer: _dock(context, c) == null ? _legal(context, c) : null,
          children: _body(context, c),
        );
      },
    );
  }

  /// Restore · Terms · Privacy, at the bottom when there is no dock.
  Widget _legal(BuildContext context, SubscriptionController c) {
    final s = c.status!;
    return LegalLinks(
      onRestore: c.actions.restore || s.store
          ? () => openRestore(context, c)
          : null,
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

    line ??= shown == 'free' ? 'You can keep using Free.' : null;
    final status = _notice(context, c, notice, paidName, until);
    final paidPlan = shown != 'free';
    final starter = plan != null && isStarterWeekly(plan.freezePolicy);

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
      // The web billing page didn't open: no link, or no browser.
      if (c.openError case final problem?)
        ErrorCard(
          problem: problem,
          screen: 'subscription',
          doing: 'open the billing page',
          onRetry: c.openPortal,
          onDismiss: c.clearOpenError,
        ),
      ?status,
      PlanNote(
        tier: shown,
        // Gaegu's curly apostrophe is as wide as a letter.
        title: "You're on $name${paidPlan ? '!' : ''}",
        line: line,
        perks: plan == null
            ? const []
            : [...planPerks(plan), if (paidPlan) ?freezePerk(plan)],
        ps: paidPlan && starter && plan.freezeBase > 0
            ? 'P.S. Do every habit for a week. Get 1 freeze!'
            : null,
      ),
      if (notice == PlanNotice.cancelled || notice == PlanNotice.changeBooked)
        ..._comingRows(context, c, until),
      ..._actions(context, c, notice),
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
      );
    }
    if (s.waiting) {
      return StatusCard(
        title: c.ios ? 'Waiting for approval' : 'Payment pending',
        body: c.ios
            ? 'A parent needs to say yes in Ask to Buy.'
            : 'Follow the steps in Google Play to finish.',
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

  /// What the person may do about the plan, and who bills it.
  List<Widget> _actions(
    BuildContext context,
    SubscriptionController c,
    PlanNotice notice,
  ) {
    final s = c.status!;
    final a = c.actions;
    if (!s.hasAccess || notice == PlanNotice.paymentFailed) return const [];
    final List<Widget> buttons;
    final String by;
    if (s.store && a.manageStore) {
      final changing =
          notice == PlanNotice.changeBooked || notice == PlanNotice.cancelled;
      final change =
          a.changePlan && !changing && notice != PlanNotice.pauseBooked;
      final manage =
          notice != PlanNotice.cancelled && notice != PlanNotice.pauseBooked;
      buttons = [
        if (change)
          PaperButton(
            label: 'Change plan',
            onPressed: () => openChangePlan(context, c),
          ),
        if (manage)
          PaperButton(
            label: c.manageFailed ? 'Try again' : 'Manage or cancel',
            kind: change ? PaperButtonKind.secondary : PaperButtonKind.primary,
            external: true,
            onPressed: c.manageStore,
          ),
      ];
      by = 'You pay through ${c.company}.';
    } else if (s.source == BillingSource.web && a.manageWeb) {
      buttons = [
        if (notice != PlanNotice.cancelled)
          PaperButton(
            label: 'Manage subscription',
            kind: PaperButtonKind.secondary,
            external: true,
            onPressed: c.opening ? null : c.openPortal,
          ),
      ];
      by = 'You pay on the web.';
    } else if (s.source == BillingSource.web && a.cancelInApp) {
      buttons = [
        PaperButton(
          label: 'See plans',
          kind: PaperButtonKind.secondary,
          onPressed: () => openWebPlans(context, c),
        ),
        if (s.autoRenew && notice != PlanNotice.cancelled)
          PaperButton(
            label: 'Cancel subscription',
            kind: PaperButtonKind.danger,
            onPressed: () => _cancelWeb(context, c),
          ),
      ];
      by = 'You subscribed on the web.';
    } else {
      return const [];
    }
    if (buttons.isEmpty) return const [];
    final t = GlassTokens.of(context);
    return [
      const SizedBox(height: 20),
      for (final b in buttons) ...[b, const SizedBox(height: 12)],
      Text(
        by,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, color: t.muted),
      ),
    ];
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
    if (problem == null) {
      await c.loadPreview();
      return;
    }
    // It may have worked: reload first, and say nothing if it did.
    await c.load();
    if (!context.mounted || c.error != null) return;
    if (!(c.status?.autoRenew ?? false)) return;
    await showErrorSheet(
      context,
      problem,
      screen: 'subscription',
      doing: 'stop renewal',
      onRetry: () => _cancelWeb(context, c),
    );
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
