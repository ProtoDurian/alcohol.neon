import '../core/problem.dart';
import '../generated/zinc/models/checkout_req.dart';
import '../generated/zinc/models/checkout_res.dart';
import '../generated/zinc/models/checkout_update_req.dart';
import '../generated/zinc/models/downgrade_preview_res.dart';
import '../generated/zinc/models/keep_habits_req.dart';
import '../generated/zinc/models/keep_habits_res.dart';
import '../generated/zinc/models/plan_res.dart';
import '../generated/zinc/models/subscription_cta_res.dart';
import '../generated/zinc/models/subscription_res.dart';
import '../generated/zinc/models/web_handoff_req.dart';
import '../generated/zinc/models/web_handoff_res.dart';
import '../networking/api_client.dart';

/// zinc subscription CTA + web-handoff endpoints. The CTA tells the app which
/// subscription action it may show for this platform+storefront (steering
/// rules); the handoff mints a one-time-token magic link into the web billing
/// portal for the signed-in user.
class SubscriptionRepository {
  final ApiClient _api;
  SubscriptionRepository(this._api);

  static const _subscription = '/api/v1.0/Subscription';
  static const _auth = '/api/v1.0/Auth';

  /// Which CTA variant to show (`GET /Subscription/{userId}/cta`). With
  /// `storeBilling`, zinc answers web / store / manage / neutral and the
  /// actions allowed; treat anything unknown as neutral.
  Future<Result<SubscriptionCtaRes>> cta(
    String userId, {
    required String platform,
    String? storefront,
  }) {
    return _api.get(
      '$_subscription/$userId/cta',
      (j) => SubscriptionCtaRes.fromJson(j as Map<String, Object?>),
      query: {
        'platform': platform,
        'storefront': storefront,
        'storeBilling': 'true',
      },
    );
  }

  /// Starts a purchase of [tier] (`POST /Subscription/{userId}/checkout`).
  /// zinc picks the route (store or web) and blocks a second paid source.
  Future<Result<CheckoutRes>> checkout(
    String userId, {
    required String tier,
    required String platform,
    String? storefront,
  }) {
    return _api.post(
      '$_subscription/$userId/checkout',
      CheckoutReq(
        tier: tier,
        platform: platform,
        storefront: storefront,
      ).toJson(),
      (j) => CheckoutRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Tells zinc how a store purchase ended without a payment: `pending`
  /// (Ask to Buy, a slow Google payment) or `closed`.
  Future<Result<SubscriptionRes>> updateCheckout(
    String userId,
    String attemptId,
    String result,
  ) {
    return _api.post(
      '$_subscription/$userId/checkout/$attemptId',
      CheckoutUpdateReq(result: result).toJson(),
      (j) => SubscriptionRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Asks zinc to read the store plan from RevenueCat now
  /// (`POST /Subscription/{userId}/sync`).
  Future<Result<SubscriptionRes>> sync(String userId) {
    return _api.post(
      '$_subscription/$userId/sync',
      null,
      (j) => SubscriptionRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Stops a web plan's renewal (`POST /Subscription/{userId}/cancel`).
  Future<Result<SubscriptionRes>> cancel(String userId) {
    return _api.post(
      '$_subscription/$userId/cancel',
      null,
      (j) => SubscriptionRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Which habits stay on [tier], and how many it allows.
  Future<Result<DowngradePreviewRes>> downgradePreview(
    String userId,
    String tier,
  ) {
    return _api.get(
      '$_subscription/$userId/downgrade-preview',
      (j) => DowngradePreviewRes.fromJson(j as Map<String, Object?>),
      query: {'tier': tier},
    );
  }

  /// Saves the habits to keep when a smaller plan starts.
  Future<Result<KeepHabitsRes>> keepHabits(
    String userId,
    List<String> habitIds,
  ) {
    return _api.put(
      '$_subscription/$userId/keep-habits',
      KeepHabitsReq(habitIds: habitIds).toJson(),
      (j) => KeepHabitsRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Every plan with its limits (`GET /Subscription/plans`).
  Future<Result<List<PlanRes>>> plans() {
    return _api.get(
      '$_subscription/plans',
      (j) => (j as List)
          .map((e) => PlanRes.fromJson(e as Map<String, Object?>))
          .toList(),
    );
  }

  /// The user's subscription, including the tier (`GET /Subscription/{userId}`).
  Future<Result<SubscriptionRes>> current(String userId) {
    return _api.get(
      '$_subscription/$userId',
      (j) => SubscriptionRes.fromJson(j as Map<String, Object?>),
    );
  }

  /// Mints the magic-link URL into the web billing portal for the caller
  /// (`POST /Auth/web-handoff`). The server only ever mints for the token's
  /// own subject; restricted storefronts get a 403 Problem.
  Future<Result<WebHandoffRes>> webHandoff({
    required String platform,
    String? storefront,
  }) {
    return _api.post(
      '$_auth/web-handoff',
      WebHandoffReq(platform: platform, storefront: storefront).toJson(),
      (j) => WebHandoffRes.fromJson(j as Map<String, Object?>),
    );
  }
}
