import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/app_config.dart';

/// How a store purchase or restore ended, in the words the screens use.
enum StoreOutcome {
  /// The store took the payment (or the account already had the plan). zinc
  /// still has to confirm the plan before the app says so.
  purchased,
  cancelled,

  /// Ask to Buy (Apple) or a slow payment method (Google).
  pending,
  failed,

  /// The store gave an error that can mean paid or not paid.
  unsure,

  /// The store account already pays for another LazyTax account.
  otherAccount,

  /// The store can't sell here: no key, or the store isn't set up.
  unavailable,
}

/// A plan's price as the store shows it, such as `S$6.98`.
class StorePrice {
  final String productId;
  final String text;
  final double amount;
  final String currency;
  const StorePrice({
    required this.productId,
    required this.text,
    required this.amount,
    required this.currency,
  });
}

/// The end of a store call, with the entitlements the store account has.
class StoreResult {
  final StoreOutcome outcome;
  final Set<String> entitlements;
  const StoreResult(this.outcome, [this.entitlements = const {}]);
}

/// Apple In-App Purchase and Google Play Billing, through RevenueCat. zinc
/// owns the plan: these calls only move money in the store, and the screens
/// wait for zinc to confirm the plan before they say it changed.
abstract class StoreBilling {
  /// The store name the screens use: `Apple` or `Google Play`.
  String get company;

  /// Signs the store SDK in as the LazyTax user, so RevenueCat's app user ID
  /// is the LazyTax user ID. Call before any other method.
  Future<bool> signIn(String userId);

  /// Why the last [signIn] failed, such as RevenueCat's error code and
  /// message; null when it worked.
  String? get lastError;

  /// Store prices for zinc's product IDs, keyed by that ID. A product the
  /// store didn't return is missing from the map.
  Future<Map<String, StorePrice>> prices(
    List<({String productId, String? basePlanId})> products,
  );

  /// Sends the store account's purchases to RevenueCat
  /// (`syncPurchasesForResult`). Runs before every purchase, so an old
  /// purchase is found before the person pays twice.
  Future<StoreResult> sync();

  /// Buys [productId]. With [replacing], changes from that product: right away
  /// on an upgrade, at the next renewal when [deferred].
  Future<StoreResult> buy(
    String productId, {
    String? basePlanId,
    String? replacing,
    bool deferred = false,
  });

  /// Restores past purchases. Never charges.
  Future<StoreResult> restore();

  /// Where the person manages or cancels the store subscription.
  Future<Uri> manageUrl();
}

/// A store error in one line: RevenueCat's code and message.
String describeStoreError(Object e) =>
    e is PlatformException ? '${e.code} ${e.message ?? ''}'.trim() : '$e';

/// [StoreBilling] on RevenueCat's SDK.
class RevenueCatBilling implements StoreBilling {
  RevenueCatBilling({AppConfig? config}) : _config = config;

  final AppConfig? _config;
  static String? _signedIn;
  String? _lastError;

  @override
  String? get lastError => _lastError;

  AppConfig get _cfg => _config ?? AppConfig.current;
  String get _key =>
      Platform.isIOS ? _cfg.revenueCatAppleKey : _cfg.revenueCatGoogleKey;

  @override
  String get company => Platform.isIOS ? 'Apple' : 'Google Play';

  @override
  Future<bool> signIn(String userId) async {
    if (_key.isEmpty) {
      _lastError = 'This build has no RevenueCat key.';
      return false;
    }
    try {
      if (!await Purchases.isConfigured) {
        await Purchases.configure(
          PurchasesConfiguration(_key)..appUserID = userId,
        );
      } else if (_signedIn != userId) {
        await Purchases.logIn(userId);
      }
      _signedIn = userId;
      _lastError = null;
      return true;
    } on PlatformException catch (e) {
      _lastError = 'RevenueCat sign-in: ${describeStoreError(e)}';
      developer.log(_lastError!, name: 'store', error: e);
      return false;
    }
  }

  @override
  Future<Map<String, StorePrice>> prices(
    List<({String productId, String? basePlanId})> products,
  ) async {
    final found = await Purchases.getProducts([
      for (final p in products) p.productId,
    ]);
    return {
      for (final p in products)
        if (_match(found, p.productId, p.basePlanId) case final s?)
          p.productId: StorePrice(
            productId: s.identifier,
            text: s.priceString,
            amount: s.price,
            currency: s.currencyCode,
          ),
    };
  }

  /// Google returns one product per base plan, as `pro_monthly:monthly`.
  static StoreProduct? _match(
    List<StoreProduct> found,
    String id,
    String? basePlan,
  ) {
    for (final want in [if (basePlan != null) '$id:$basePlan', id]) {
      for (final s in found) {
        if (s.identifier == want) return s;
      }
    }
    for (final s in found) {
      if (s.identifier.startsWith('$id:')) return s;
    }
    return null;
  }

  @override
  Future<StoreResult> sync() => _guard(() async {
    final r = await Purchases.syncPurchasesForResult();
    return _active(StoreOutcome.purchased, r.customerInfo);
  });

  @override
  Future<StoreResult> buy(
    String productId, {
    String? basePlanId,
    String? replacing,
    bool deferred = false,
  }) => _guard(() async {
    final found = await Purchases.getProducts([productId]);
    final product = _match(found, productId, basePlanId);
    if (product == null) return const StoreResult(StoreOutcome.failed);
    final change = replacing == null || !Platform.isAndroid
        ? null
        : StoreProductChangeInfo(
            replacing,
            replacementMode: deferred
                ? StoreReplacementMode.deferred
                : StoreReplacementMode.chargeProratedPrice,
          );
    final r = await Purchases.purchase(
      PurchaseParams.storeProduct(product, productChangeInfo: change),
    );
    return _active(StoreOutcome.purchased, r.customerInfo);
  });

  @override
  Future<StoreResult> restore() => _guard(
    () async =>
        _active(StoreOutcome.purchased, await Purchases.restorePurchases()),
  );

  @override
  Future<Uri> manageUrl() async {
    try {
      final url = (await Purchases.getCustomerInfo()).managementURL;
      if (url != null && url.startsWith('https://')) return Uri.parse(url);
    } on PlatformException {
      // The store's own page below works without RevenueCat.
    }
    return Platform.isIOS
        ? Uri.parse('https://apps.apple.com/account/subscriptions')
        : Uri.parse('https://play.google.com/store/account/subscriptions');
  }

  static StoreResult _active(StoreOutcome outcome, CustomerInfo info) =>
      StoreResult(outcome, info.entitlements.active.keys.toSet());

  static Future<StoreResult> _guard(Future<StoreResult> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      return StoreResult(outcomeOf(PurchasesErrorHelper.getErrorCode(e)));
    }
  }

  /// What a RevenueCat error means for the person. A store problem or a lost
  /// connection can mean paid or not paid, so those are [StoreOutcome.unsure].
  static StoreOutcome outcomeOf(PurchasesErrorCode code) => switch (code) {
    PurchasesErrorCode.purchaseCancelledError => StoreOutcome.cancelled,
    PurchasesErrorCode.paymentPendingError => StoreOutcome.pending,
    PurchasesErrorCode.productAlreadyPurchasedError => StoreOutcome.purchased,
    PurchasesErrorCode.receiptAlreadyInUseError ||
    PurchasesErrorCode.receiptInUseByOtherSubscriberError ||
    PurchasesErrorCode.purchaseBelongsToOtherUser => StoreOutcome.otherAccount,
    PurchasesErrorCode.storeProblemError ||
    PurchasesErrorCode.networkError ||
    PurchasesErrorCode.offlineConnectionError ||
    PurchasesErrorCode.unknownError ||
    PurchasesErrorCode.unknownBackendError ||
    PurchasesErrorCode.unexpectedBackendResponseError ||
    PurchasesErrorCode.productRequestTimeout ||
    PurchasesErrorCode.operationAlreadyInProgressError => StoreOutcome.unsure,
    PurchasesErrorCode.configurationError ||
    PurchasesErrorCode.invalidCredentialsError ||
    PurchasesErrorCode.invalidAppleSubscriptionKeyError ||
    PurchasesErrorCode.apiEndpointBlocked => StoreOutcome.unavailable,
    _ => StoreOutcome.failed,
  };
}
