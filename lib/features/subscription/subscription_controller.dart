import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/problem.dart';
import '../../data/protection_repository.dart';
import '../../data/subscription_repository.dart';
import '../../generated/zinc/models/checkout_res.dart';
import '../../generated/zinc/models/downgrade_preview_res.dart';
import '../../generated/zinc/models/plan_res.dart';
import '../../generated/zinc/models/subscription_cta_res.dart';
import '../../generated/zinc/models/subscription_res.dart';
import '../../services/store_billing.dart';
import '../../services/storefront_service.dart';
import 'billing_status.dart';

/// The CTA the screen may render. Unknown server variants map to [neutral] so
/// new variants can ship server-side without breaking old app builds.
enum SubscriptionCtaVariant { web, store, manage, neutral }

/// How a purchase, plan change or restore ended, as the screens show it.
enum BillingEnd {
  /// zinc confirmed the plan. Screens 3.5 and 9.2.
  confirmed,

  /// The store took the payment, but zinc hasn't confirmed yet. Screen 3.4.
  checking,

  /// The person closed the store sheet. Screen 3.6.
  cancelled,

  /// Ask to Buy or a slow Google payment. Screens 3.7 and 3.9.
  pending,
  failed,

  /// Paid or not paid: we can't tell. Screen 3.11.
  unsure,

  /// The store account pays for another LazyTax account. Screen 9.4.
  otherAccount,

  /// The price differs from the one shown. Screen 3.12.
  priceChanged,

  /// Another paid source exists. Screen 3.13.
  conflict,

  /// Web checkout opened in the browser. Screen 3.3.
  webOpened,

  /// Restore found nothing. Screen 9.3.
  nothingFound,

  /// Restore found a purchase zinc can't match. Screen 9.5.
  noOwner,

  /// The store or zinc couldn't be reached. Screen 9.6.
  checkFailed,

  /// The store can't sell here (no RevenueCat key, or not set up).
  unavailable,
}

/// The Subscription screens' state: the plan from zinc, what zinc allows
/// on this phone and storefront, plan limits and store prices, and the
/// purchase, restore, manage and cancel actions.
class SubscriptionController extends ChangeNotifier {
  final SubscriptionRepository _repo;
  final StorefrontService _storefront;
  final StoreBilling? _store;
  final ProtectionRepository? _protections;
  final String _userId;
  final Future<bool> Function(Uri) _launcher;
  final bool _ios;

  /// How long to wait between asking zinc whether a store payment landed.
  final Duration confirmDelay;

  final bool Function()? _showStoreErrors;

  /// Show [pricesError] on screen: on pichu, so a tester can report it.
  bool get showStoreErrors => _showStoreErrors?.call() ?? false;

  SubscriptionController({
    required SubscriptionRepository repository,
    required StorefrontService storefront,
    required String userId,
    StoreBilling? store,
    ProtectionRepository? protections,
    Future<bool> Function(Uri)? launcher,
    bool? ios,
    this.confirmDelay = const Duration(seconds: 2),
    bool Function()? showStoreErrors,
  }) : _showStoreErrors = showStoreErrors,
       _repo = repository,
       _storefront = storefront,
       _store = store,
       _protections = protections,
       _userId = userId,
       _ios = ios ?? Platform.isIOS,
       _launcher =
           launcher ??
           ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  /// The last plan zinc confirmed, kept for the offline screen (2.7).
  static BillingStatus? _lastKnown;

  bool _loading = true;
  Problem? _error;
  bool _offline = false;
  SubscriptionCtaRes? _cta;
  BillingStatus? _status;
  StorefrontInfo? _storefrontInfo;
  List<PlanRes> _plans = const [];
  Map<String, StorePrice> _prices = const {};
  String? _pricesError;
  bool _pricesLoaded = false;
  bool _busy = false;
  bool _opening = false;
  Problem? _openError;
  bool _manageFailed = false;
  bool _disposed = false;

  bool get loading => _loading;
  Problem? get error => _error;

  /// zinc couldn't be reached; [status] is the last plan seen on this phone.
  bool get offline => _offline;
  BillingStatus? get status => _status;
  String? get tier => _status?.tier ?? _cta?.tier;
  bool get ios => _ios;

  /// `Apple` or `Google Play`: the store that bills [status], or this
  /// phone's store when nothing is paid yet.
  String get company => switch (_status?.source) {
    BillingSource.apple => 'Apple',
    BillingSource.google => 'Google Play',
    _ => _ios ? 'Apple' : 'Google Play',
  };

  /// The store's own name: `the App Store` or `Google Play`.
  String get storeName => company == 'Apple' ? 'the App Store' : 'Google Play';

  BillingActions get actions =>
      _cta == null ? BillingActions(const []) : BillingActions.fromCta(_cta!);

  SubscriptionCtaVariant get variant => switch (_cta?.variant) {
    'web' || 'subscribe' => SubscriptionCtaVariant.web,
    'store' => SubscriptionCtaVariant.store,
    'manage' => SubscriptionCtaVariant.manage,
    // null, 'neutral' and any variant this build doesn't know -> neutral
    // (never sell unless the server explicitly said we may).
    _ => SubscriptionCtaVariant.neutral,
  };

  /// Paid plans, cheapest first.
  List<PlanRes> get paidPlans =>
      [..._plans.where((p) => p.priceCents > 0)]
        ..sort((a, b) => a.priceCents.compareTo(b.priceCents));
  List<PlanRes> get plans => _plans;

  PlanRes? planFor(String? tier) {
    for (final p in _plans) {
      if (p.key?.toLowerCase() == tier?.toLowerCase()) return p;
    }
    return null;
  }

  /// The limits of the user's plan, when zinc listed it.
  PlanRes? get plan => planFor(tier);

  /// The next plan up from the user's. Null on the top plan.
  PlanRes? get nextPlan {
    final sorted = [..._plans]
      ..sort((a, b) => a.priceCents.compareTo(b.priceCents));
    final i = sorted.indexWhere((p) => p.key?.toLowerCase() == tier);
    return i < 0 || i + 1 >= sorted.length ? null : sorted[i + 1];
  }

  /// The price to show for [plan]: the store's on the store route, zinc's on
  /// the web. Null when the store has no price for it (screen 2.6).
  String? priceOf(PlanRes plan) {
    if (actions.checkoutWeb && !actions.checkoutStore) return webPrice(plan);
    final id = plan.storeProductId;
    return id == null ? null : _prices[id]?.text;
  }

  /// zinc's price, such as `US$4.99`.
  static String webPrice(PlanRes plan) {
    final c = (plan.currency ?? 'USD').toUpperCase();
    final symbol = c == 'USD' ? r'US$' : '$c ';
    return '$symbol${(plan.priceCents / 100).toStringAsFixed(2)}';
  }

  bool get pricesLoaded => _pricesLoaded;

  /// Why the store gave no price for a plan, when it didn't; null otherwise.
  String? get pricesError => _pricesError;
  bool get busy => _busy;
  bool get opening => _opening;
  Problem? get openError => _openError;

  /// Closes the card that says the web billing page didn't open.
  void clearOpenError() {
    _openError = null;
    _notify();
  }

  /// The store's subscription page didn't open. Screen 4.5.
  bool get manageFailed => _manageFailed;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    _loading = _status == null && !_offline;
    _error = null;
    _notify();

    // All three at once: the CTA waits only for the storefront, not for the
    // plan. The screen shows both together, so it waits for the slower.
    final plans = _plans.isEmpty ? _repo.plans() : null;
    final current = _repo.current(_userId);
    final cta = await _fetchCta();
    if (await plans case Ok(:final value)) _plans = value;
    switch (await current) {
      case Ok(:final value):
        _setStatus(value);
        _offline = false;
      case Err(:final problem):
        if (problem.noAnswer && _lastKnown != null) {
          _status = _lastKnown;
          _offline = true;
        } else {
          _error = problem;
        }
    }
    switch (cta) {
      case Ok(:final value):
        _cta = value;
      case Err(:final problem):
        if (!_offline) _error ??= problem;
    }
    _loading = false;
    _notify();
    await Future.wait([
      loadPreview(),
      if (actions.checkoutStore || actions.changePlan) loadPrices(),
    ]);
  }

  /// zinc's CTA for this phone's storefront: [known] when this screen has
  /// it already, else asked now.
  Future<Result<SubscriptionCtaRes>> _fetchCta([StorefrontInfo? known]) async {
    final info = _storefrontInfo = known ?? await _storefront.resolve();
    return _repo.cta(
      _userId,
      platform: info.platform,
      storefront: info.countryCode,
    );
  }

  /// Shows a plan zinc sent after a purchase, plan change, restore or cancel.
  /// What the screen offers depends on the plan, so when the plan changed
  /// the CTA is fetched first and both show together; the actions never pop
  /// in after the plan card.
  Future<void> _applyStatus(SubscriptionRes r) async {
    String plan(SubscriptionRes? r) =>
        jsonEncode(r == null ? null : (r.toJson()..remove('checkedAt')));
    if (plan(r) != plan(_statusRes) && _cta != null) {
      if (await _fetchCta(_storefrontInfo) case Ok(:final value)) {
        _cta = value;
      }
    }
    _setStatus(r);
    _notify();
  }

  /// Only the plan from zinc, for Today's notices and the delete warning:
  /// no storefront, CTA or prices. Leaves [status] null when zinc can't
  /// answer.
  Future<void> loadStatus() async {
    if (await _repo.current(_userId) case Ok(:final value)) {
      _setStatus(value);
      if (_plans.isEmpty) {
        if (await _repo.plans() case Ok(:final value)) _plans = value;
      }
      await loadPreview();
    }
    _loading = false;
    _notify();
  }

  SubscriptionRes? _statusRes;

  void _setStatus(SubscriptionRes r) {
    _statusRes = r;
    final before = _lastKnown?.state;
    _status = BillingStatus.from(r);
    if (_status!.state == BillingState.active &&
        (before == BillingState.grace || before == BillingState.retrying)) {
      _recovered = true;
    }
    _lastKnown = _status;
  }

  bool _recovered = false;

  /// A failed payment went through since the last check. Screen 8.5.
  bool get recovered => _recovered;

  DowngradePreviewRes? _preview;

  /// The habits on the smaller plan that starts next, when one is coming.
  DowngradePreviewRes? get preview => _preview;

  /// The tier that starts at the next renewal: a booked downgrade, or Free
  /// after a cancel. Null when nothing smaller is coming.
  String? get comingTier {
    final s = _status;
    if (s == null || !s.hasAccess) return null;
    if (s.downgradeBooked) return s.nextTier;
    if (!s.autoRenew || s.pauseAt != null) return 'free';
    return null;
  }

  /// How many habits stop when [comingTier] starts, or 0.
  int get habitsOver {
    final p = _preview;
    final max = p?.habitsMax;
    if (p == null || max == null) return 0;
    final n = p.habits?.length ?? 0;
    return n > max ? n - max : 0;
  }

  Future<void> loadPreview() async {
    final tier = comingTier;
    if (tier == null) {
      _preview = null;
      return;
    }
    if (await _repo.downgradePreview(_userId, tier) case Ok(:final value)) {
      _preview = value;
      _notify();
    }
  }

  /// The habits that fit on [tier], for Change plan's "What changes".
  Future<DowngradePreviewRes?> previewFor(String tier) async =>
      switch (await _repo.downgradePreview(_userId, tier)) {
        Ok(:final value) => value,
        Err() => null,
      };

  /// How many freezes the user holds now, for Change plan's "What changes";
  /// null when unknown.
  Future<int?> freezesHeld() async =>
      switch (await _protections?.balance(_userId)) {
        Ok(:final value) => value.balance,
        _ => null,
      };

  /// Saves the habits to keep on the coming plan.
  Future<Problem?> keepHabits(List<String> ids) async {
    switch (await _repo.keepHabits(_userId, ids)) {
      case Ok():
        await loadPreview();
        return null;
      case Err(:final problem):
        return problem;
    }
  }

  /// Store prices for every paid plan. Screen 2.6 shows a plan without one.
  Future<void> loadPrices() async {
    final store = _store;
    _pricesError = null;
    if (store == null || !await store.signIn(_userId)) {
      _pricesError = store?.lastError ?? 'This phone has no store.';
      _logPrices(_pricesError!);
      _pricesLoaded = true;
      _notify();
      return;
    }
    final wanted = [
      for (final p in paidPlans)
        if (p.storeProductId case final id?)
          (productId: id, basePlanId: p.storeBasePlanId),
    ];
    try {
      _prices = await store.prices(wanted);
      final missing = [
        for (final w in wanted)
          if (!_prices.containsKey(w.productId)) w.productId,
      ];
      if (missing.isNotEmpty) {
        _pricesError = 'The store has no ${missing.join(' or ')}.';
        _logPrices(_pricesError!);
      }
    } catch (e, stack) {
      _prices = const {};
      _pricesError = 'Store prices: ${describeStoreError(e)}';
      _logPrices(_pricesError!, e, stack);
    }
    _pricesLoaded = true;
    _notify();
  }

  static void _logPrices(String why, [Object? error, StackTrace? stack]) {
    debugPrint('Store prices failed: $why');
    developer.log(why, name: 'store', error: error, stackTrace: stack);
  }

  /// Buys [tier] on the route zinc picks. [shownPrice] is the price the
  /// person saw, so a changed price stops the purchase (screen 3.12).
  Future<BillingEnd> buy(String tier, {String? shownPrice}) =>
      _run(() => _buy(tier, shownPrice: shownPrice));

  /// Changes a store plan to [tier]: an upgrade starts now, a downgrade at
  /// the next renewal (screens 5.1 and 5.2).
  Future<BillingEnd> changePlan(String tier, {String? shownPrice}) =>
      _run(() => _buy(tier, shownPrice: shownPrice, change: true));

  Future<BillingEnd> _run(Future<BillingEnd> Function() f) async {
    if (_busy) return BillingEnd.checking;
    _busy = true;
    _notify();
    try {
      return await f();
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<BillingEnd> _buy(
    String tier, {
    String? shownPrice,
    bool change = false,
  }) async {
    final info = _storefrontInfo ?? await _storefront.resolve();
    final checkout = await _repo.checkout(
      _userId,
      tier: tier,
      platform: info.platform,
      storefront: info.countryCode,
    );
    final CheckoutRes c;
    switch (checkout) {
      case Ok(:final value):
        c = value;
      case Err(:final problem):
        return problem.code == 'billing_source_conflict'
            ? BillingEnd.conflict
            : problem.status == 503
            ? BillingEnd.unavailable
            : problem.noAnswer
            ? BillingEnd.checkFailed
            : BillingEnd.failed;
    }

    if (c.route == 'web') {
      final uri = Uri.tryParse(c.handoffUrl ?? '');
      if (uri == null || uri.scheme != 'https') return BillingEnd.failed;
      return await _launcher(uri) ? BillingEnd.webOpened : BillingEnd.failed;
    }

    final store = _store;
    final productId = c.storeProductId;
    if (store == null || productId == null || !await store.signIn(_userId)) {
      return BillingEnd.unavailable;
    }

    // Find an old purchase before the person pays again.
    final synced = await store.sync();
    if (synced.outcome == StoreOutcome.otherAccount) {
      return BillingEnd.otherAccount;
    }
    if (!change && synced.entitlements.contains(tier)) {
      return _confirm(tier);
    }

    final shown = shownPrice;
    if (shown != null) {
      final now = await store.prices([
        (productId: productId, basePlanId: c.storeBasePlanId),
      ]);
      final fresh = now[productId]?.text;
      if (fresh != null && fresh != shown) {
        _prices = {..._prices, productId: now[productId]!};
        await _repo.updateCheckout(_userId, c.attemptId, 'closed');
        return BillingEnd.priceChanged;
      }
    }

    final from = change ? planFor(_status?.planTier)?.storeProductId : null;
    final down = change && _rank(tier) < _rank(_status?.planTier);
    final bought = await store.buy(
      productId,
      basePlanId: c.storeBasePlanId,
      replacing: from,
      deferred: down,
    );
    switch (bought.outcome) {
      case StoreOutcome.purchased:
        return _confirm(tier, booked: down);
      case StoreOutcome.cancelled:
        await _repo.updateCheckout(_userId, c.attemptId, 'closed');
        // On iPhone a cancel can also mean the Apple account already has
        // the plan, so ask zinc once more.
        if (_ios && await _confirmOnce(tier, booked: down)) {
          return BillingEnd.confirmed;
        }
        return BillingEnd.cancelled;
      case StoreOutcome.pending:
        if (await _repo.updateCheckout(_userId, c.attemptId, 'pending') case Ok(
          :final value,
        )) {
          await _applyStatus(value);
        }
        return BillingEnd.pending;
      case StoreOutcome.otherAccount:
        return BillingEnd.otherAccount;
      case StoreOutcome.unsure:
        return BillingEnd.unsure;
      case StoreOutcome.unavailable:
        return BillingEnd.unavailable;
      case StoreOutcome.failed:
        await _repo.updateCheckout(_userId, c.attemptId, 'closed');
        return BillingEnd.failed;
    }
  }

  static int _rank(String? tier) =>
      const ['free', 'pro', 'ultimate'].indexOf(tier ?? 'free');

  /// Asks zinc to read the store plan until it shows [tier] (or, for a
  /// downgrade, books it).
  Future<BillingEnd> _confirm(String tier, {bool booked = false}) async {
    for (var i = 0; i < 4; i++) {
      if (await _confirmOnce(tier, booked: booked)) return BillingEnd.confirmed;
      if (i < 3) await Future<void>.delayed(confirmDelay);
    }
    return BillingEnd.checking;
  }

  Future<bool> _confirmOnce(String tier, {bool booked = false}) async {
    if (await _repo.sync(_userId) case Ok(:final value)) {
      await _applyStatus(value);
      final s = _status!;
      return booked ? s.nextTier == tier : s.tier == tier && s.hasAccess;
    }
    return false;
  }

  /// Asks zinc again (Check status). True when zinc shows a paid plan.
  Future<bool> checkStatus() async {
    if (await _repo.sync(_userId) case Ok(:final value)) {
      await _applyStatus(value);
      return _status!.paid;
    }
    await load();
    return _status?.paid ?? false;
  }

  /// Restores past store purchases (section 9). Never charges.
  Future<BillingEnd> restore() => _run(() async {
    final was = _status?.paid ?? false;
    final store = _store;
    if (store != null && await store.signIn(_userId)) {
      final r = await store.restore();
      switch (r.outcome) {
        case StoreOutcome.otherAccount:
          return BillingEnd.otherAccount;
        case StoreOutcome.unsure ||
            StoreOutcome.failed ||
            StoreOutcome.unavailable:
          return BillingEnd.checkFailed;
        default:
          break;
      }
    }
    switch (await _repo.sync(_userId)) {
      case Ok(:final value):
        await _applyStatus(value);
      case Err():
        return BillingEnd.checkFailed;
    }
    final s = _status!;
    if (s.supportRequired) return BillingEnd.noOwner;
    _restoredWasActive = was;
    return s.paid ? BillingEnd.confirmed : BillingEnd.nothingFound;
  });

  bool _restoredWasActive = false;

  /// The plan restore found was already active (title "Pro is already
  /// active" instead of "Pro is back!").
  bool get restoredWasActive => _restoredWasActive;

  /// Opens the store's subscription page.
  Future<void> manageStore() async {
    _manageFailed = false;
    final store = _store;
    final ok = store != null && await _launcher(await store.manageUrl());
    _manageFailed = !ok;
    _notify();
  }

  /// Stops a web plan's renewal (screens 6.2 and 6.3).
  Future<Problem?> cancelWeb() async {
    _busy = true;
    _notify();
    final res = await _repo.cancel(_userId);
    if (res case Ok(:final value)) await _applyStatus(value);
    _busy = false;
    switch (res) {
      case Ok():
        _notify();
        return null;
      case Err(:final problem):
        _notify();
        return problem;
    }
  }

  /// Mints the magic link and opens the web billing page in the browser.
  /// The URL is a live one-time login credential: https-only, system
  /// browser only.
  Future<void> openPortal() async {
    final info = _storefrontInfo ?? await _storefront.resolve();
    _opening = true;
    _openError = null;
    _notify();

    final res = await _repo.webHandoff(
      platform: info.platform,
      storefront: info.countryCode,
    );
    switch (res) {
      case Ok(:final value):
        final uri = Uri.tryParse(value.url ?? '');
        if (uri == null || uri.scheme != 'https') {
          _openError = Problem.local(
            'Could not open the billing portal',
            type: 'neon:handoff',
            detail: 'The server returned an unusable portal link.',
          );
        } else if (!await _launcher(uri)) {
          _openError = Problem.local(
            'Could not open the browser',
            type: 'neon:handoff',
            detail: 'No browser was available to open the billing portal.',
          );
        }
      case Err(:final problem):
        _openError = problem;
    }
    _opening = false;
    _notify();
  }
}
