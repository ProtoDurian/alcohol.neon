import '../../generated/zinc/models/pending_purchase_res.dart';
import '../../generated/zinc/models/subscription_cta_res.dart';
import '../../generated/zinc/models/subscription_res.dart';

/// Who bills the plan.
enum BillingSource { none, web, apple, google }

/// What zinc says happened to the paid plan.
enum BillingState { none, active, grace, retrying, paused, ended }

/// The one notice card the Subscription page shows, if any.
enum PlanNotice {
  none,

  /// Two paid sources were found. Screen 3.13.
  conflict,

  /// A store payment failed and the plan still works. Screen 8.2.
  paymentFailed,

  /// A web payment failed outside the US iPhone: zinc retries the card, and
  /// the app has no web link. Screen 8.3.
  webPaymentFailed,

  /// The store is retrying and the plan is off. Screen 8.4.
  retrying,

  /// Google Play pauses the plan at the next renewal. Screen 8.8.
  pauseBooked,

  /// Paused in Google Play. Screen 8.9.
  paused,

  /// Renewal is off; the plan ends on [BillingStatus.accessEndsAt]. Screen 6.1.
  cancelled,

  /// A smaller plan starts at the next renewal. Screen 5.3.
  changeBooked,

  /// The plan ran out or the store gave up. Screen 8.6.
  ended,

  /// The store refunded the payment. Screen 8.7.
  refunded,

  /// The store ended the plan without a refund. Screen 8.7's other title.
  revoked,
}

/// What the app may offer, from zinc's CTA (`allowedActions`).
class BillingActions {
  final Set<String> _set;
  BillingActions(Iterable<String>? actions) : _set = {...?actions};

  bool get checkoutWeb => _set.contains('checkout_web');
  bool get checkoutStore => _set.contains('checkout_store');
  bool get canBuy => checkoutWeb || checkoutStore;
  bool get manageWeb => _set.contains('manage_web');
  bool get cancelInApp => _set.contains('cancel_in_app');
  bool get manageStore => _set.contains('manage_store');
  bool get changePlan => _set.contains('change_plan');
  bool get restore => _set.contains('restore');

  /// zinc's CTA without `storeBilling` (an older zinc): variant only.
  factory BillingActions.fromCta(SubscriptionCtaRes cta) {
    if (cta.allowedActions case final a?) return BillingActions(a);
    return BillingActions(switch (cta.variant) {
      'subscribe' => const ['checkout_web'],
      'manage' => const ['manage_web'],
      _ => const <String>[],
    });
  }
}

/// zinc's view of the user's plan (`GET /Subscription/{userId}`).
class BillingStatus {
  /// The tier in effect now: `free` when the plan gives no access.
  final String tier;

  /// The paid plan's tier, also while it is retrying, paused or ended.
  final String? planTier;
  final String? nextTier;
  final BillingSource source;
  final BillingState state;
  final bool hasAccess;
  final bool autoRenew;
  final bool supportRequired;
  final DateTime? renewsAt;
  final DateTime? accessEndsAt;
  final DateTime? graceEndsAt;
  final DateTime? pauseAt;
  final DateTime? resumeAt;
  final DateTime? endedAt;
  final String? endReason;
  final PendingPurchaseRes? pending;
  final DateTime? checkedAt;

  const BillingStatus({
    required this.tier,
    this.planTier,
    this.nextTier,
    this.source = BillingSource.none,
    this.state = BillingState.none,
    this.hasAccess = false,
    this.autoRenew = false,
    this.supportRequired = false,
    this.renewsAt,
    this.accessEndsAt,
    this.graceEndsAt,
    this.pauseAt,
    this.resumeAt,
    this.endedAt,
    this.endReason,
    this.pending,
    this.checkedAt,
  });

  factory BillingStatus.from(SubscriptionRes r) {
    DateTime? at(String? s) => s == null ? null : DateTime.tryParse(s);
    final state = switch (r.state) {
      'active' => BillingState.active,
      'grace' => BillingState.grace,
      'retrying' => BillingState.retrying,
      'paused' => BillingState.paused,
      'ended' => BillingState.ended,
      // An older zinc sends no state: a paid tier is active.
      null when (r.tier ?? 'free') != 'free' => BillingState.active,
      _ => BillingState.none,
    };
    return BillingStatus(
      tier: (r.tier ?? 'free').toLowerCase(),
      planTier: (r.planTier ?? r.tier)?.toLowerCase(),
      nextTier: r.nextTier?.toLowerCase(),
      source: switch (r.source) {
        'web' => BillingSource.web,
        'apple' => BillingSource.apple,
        'google' => BillingSource.google,
        _ when state != BillingState.none => BillingSource.web,
        _ => BillingSource.none,
      },
      state: state,
      hasAccess:
          r.hasAccess ??
          (state == BillingState.active || state == BillingState.grace),
      autoRenew: r.autoRenew ?? !r.cancelAtPeriodEnd,
      supportRequired: r.supportRequired ?? false,
      renewsAt: at(r.renewsAt) ?? (r.state == null ? at(r.periodEnd) : null),
      accessEndsAt: at(r.accessEndsAt),
      graceEndsAt: at(r.graceEndsAt),
      pauseAt: at(r.pauseAt),
      resumeAt: at(r.resumeAt),
      endedAt: at(r.endedAt),
      endReason: r.endReason,
      pending: r.pending,
      checkedAt: r.checkedAt,
    );
  }

  bool get paid => tier != 'free';
  bool get store =>
      source == BillingSource.apple || source == BillingSource.google;

  /// A store payment zinc still waits for (Ask to Buy, a slow Google payment).
  bool get waiting => pending != null && !pending!.expired;

  /// Ask to Buy or a Google payment ran out with no answer. Screen 3.8.
  bool get pendingExpired => pending?.expired ?? false;

  /// A smaller plan is booked for the next renewal.
  bool get downgradeBooked =>
      hasAccess && nextTier != null && nextTier != planTier;

  PlanNotice notice({required bool webLink}) {
    if (supportRequired) return PlanNotice.conflict;
    switch (state) {
      case BillingState.grace:
        return store || webLink
            ? PlanNotice.paymentFailed
            : PlanNotice.webPaymentFailed;
      case BillingState.retrying:
        return PlanNotice.retrying;
      case BillingState.paused:
        return PlanNotice.paused;
      case BillingState.ended:
        return switch (endReason) {
          'refunded' => PlanNotice.refunded,
          'revoked' => PlanNotice.revoked,
          _ => PlanNotice.ended,
        };
      case BillingState.active:
        if (pauseAt != null) return PlanNotice.pauseBooked;
        if (downgradeBooked) return PlanNotice.changeBooked;
        if (!autoRenew) return PlanNotice.cancelled;
        return PlanNotice.none;
      case BillingState.none:
        return PlanNotice.none;
    }
  }
}
