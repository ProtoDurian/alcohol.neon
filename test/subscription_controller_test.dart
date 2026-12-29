import 'dart:convert';

import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/data/subscription_repository.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:alcohol_neon/services/store_billing.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// SubscriptionController contracts: CTA routing (unknown -> neutral), the
/// store purchase path (sync first, zinc confirms, one paid source), and the
/// openPortal guard rails (https-only, browser never launched on a bad link).
class _FakeStorefront implements StorefrontService {
  final StorefrontInfo info;
  _FakeStorefront(this.info);

  @override
  Future<StorefrontInfo> resolve() async => info;
}

void main() {
  SubscriptionRepository repo(
    Future<http.Response> Function(http.Request) handler,
  ) {
    return SubscriptionRepository(
      ApiClient(
        baseUrl: Uri.parse('https://zinc.test'),
        tokenProvider: () async => 'token',
        client: MockClient(handler),
      ),
    );
  }

  SubscriptionController controller(
    SubscriptionRepository repository, {
    StorefrontInfo? storefront,
    Future<bool> Function(Uri)? launcher,
  }) {
    return SubscriptionController(
      repository: repository,
      storefront: _FakeStorefront(
        storefront ?? const StorefrontInfo(platform: 'ios', countryCode: 'US'),
      ),
      userId: 'user-1',
      launcher: launcher ?? (_) async => true,
    );
  }

  test('load asks for store billing with platform + storefront', () async {
    Uri? seen;
    final c = controller(
      repo((req) async {
        if (req.url.path.endsWith('/cta')) seen = req.url;
        return _json(_routeDefault(req, variant: 'web'));
      }),
    );

    await c.load();

    expect(seen!.path, '/api/v1.0/Subscription/user-1/cta');
    expect(seen!.queryParameters['platform'], 'ios');
    expect(seen!.queryParameters['storefront'], 'US');
    expect(seen!.queryParameters['storeBilling'], 'true');
    expect(c.loading, isFalse);
    expect(c.variant, SubscriptionCtaVariant.web);
    expect(c.tier, 'free');
  });

  test('load omits an unknown storefront from the query', () async {
    Uri? seen;
    final c = controller(
      repo((req) async {
        if (req.url.path.endsWith('/cta')) seen = req.url;
        return _json(_routeDefault(req, variant: 'store'));
      }),
      storefront: const StorefrontInfo(platform: 'android'),
    );

    await c.load();

    expect(seen!.queryParameters.containsKey('storefront'), isFalse);
    expect(c.variant, SubscriptionCtaVariant.store);
  });

  // Old app builds keep working because they read only `variant`; this build
  // must also stay neutral on any variant it doesn't know.
  for (final (variant, want) in [
    ('web', SubscriptionCtaVariant.web),
    ('subscribe', SubscriptionCtaVariant.web),
    ('store', SubscriptionCtaVariant.store),
    ('manage', SubscriptionCtaVariant.manage),
    ('neutral', SubscriptionCtaVariant.neutral),
    ('upsell-v2', SubscriptionCtaVariant.neutral),
  ]) {
    test('variant $variant maps to ${want.name}', () async {
      final c = controller(
        repo((req) async => _json(_routeDefault(req, variant: variant))),
      );
      await c.load();
      expect(c.variant, want);
    });
  }

  test('an unknown variant offers nothing to buy or manage', () async {
    final c = controller(
      repo(
        (req) async => _json(
          _routeDefault(req, variant: 'upsell-v2', actions: ['link_out_v9']),
        ),
      ),
    );
    await c.load();
    expect(c.actions.canBuy, isFalse);
    expect(c.actions.manageWeb, isFalse);
    expect(c.actions.manageStore, isFalse);
  });

  test('an older zinc without allowedActions: subscribe means web checkout '
      'only', () async {
    final c = controller(
      repo((req) async => _json(_routeDefault(req, variant: 'subscribe'))),
    );
    await c.load();
    expect(c.actions.checkoutWeb, isTrue);
    expect(c.actions.checkoutStore, isFalse);
  });

  test('load failure surfaces the Problem', () async {
    final c = controller(repo((req) async => http.Response('boom', 500)));

    await c.load();

    expect(c.loading, isFalse);
    expect(c.error, isA<Problem>());
  });

  group('buy', () {
    late _Zinc zinc;
    late _Store store;
    SubscriptionController buyer({bool ios = true}) => SubscriptionController(
      repository: repo(zinc.handle),
      storefront: _FakeStorefront(
        StorefrontInfo(platform: ios ? 'ios' : 'android', countryCode: 'SG'),
      ),
      store: store,
      userId: 'user-1',
      ios: ios,
      launcher: (uri) async {
        zinc.launched.add(uri);
        return true;
      },
      confirmDelay: Duration.zero,
    );

    setUp(() {
      zinc = _Zinc();
      store = _Store(zinc);
    });

    test('a store that gives no price says why instead of hiding it', () async {
      Future<String?> why() async {
        final c = buyer();
        await c.load();
        await c.loadPrices();
        expect(c.pricesLoaded, isTrue);
        return c.pricesError;
      }

      expect(await why(), isNull);
      store.stocked = {'pro_monthly'};
      expect(await why(), 'The store has no ultimate_monthly.');
      store.pricesError = PlatformException(
        code: '10',
        message: 'Error performing request.',
      );
      expect(await why(), 'Store prices: 10 Error performing request.');
      store.signInError = 'RevenueCat sign-in: 23 Invalid credentials.';
      expect(await why(), 'RevenueCat sign-in: 23 Invalid credentials.');
    });

    test('syncs the store account before the store sheet, then waits for '
        'zinc to confirm the plan', () async {
      store.onBuy = () {
        zinc.storeHas = 'pro';
        return const StoreResult(StoreOutcome.purchased, {'pro'});
      };
      final c = buyer();
      await c.load();

      final end = await c.buy('pro', shownPrice: r'S$6.98');

      expect(end, BillingEnd.confirmed);
      expect(
        store.calls,
        containsAllInOrder(['signIn:user-1', 'sync', 'buy:pro_monthly']),
      );
      expect(zinc.checkoutBody, {
        'tier': 'pro',
        'platform': 'ios',
        'storefront': 'SG',
      });
      expect(c.status!.tier, 'pro');
    });

    // The Subscription page under the picker shows the new plan as soon as
    // zinc confirms it; its "You pay through …" actions must come with it.
    test('a confirmed purchase never shows the new plan with the old '
        'actions', () async {
      store.onBuy = () {
        zinc.storeHas = 'ultimate';
        return const StoreResult(StoreOutcome.purchased, {'ultimate'});
      };
      final c = buyer();
      await c.load();
      final seen = <String>[];
      c.addListener(
        () => seen.add('${c.status?.tier} manage=${c.actions.manageStore}'),
      );

      expect(await c.buy('ultimate'), BillingEnd.confirmed);

      expect(seen, contains('ultimate manage=true'));
      expect(seen, isNot(contains('ultimate manage=false')));
    });

    test('an old purchase found by the sync confirms without a second '
        'payment', () async {
      store.syncEntitlements = {'pro'};
      zinc.storeHas = 'pro';
      final c = buyer();
      await c.load();

      expect(await c.buy('pro'), BillingEnd.confirmed);
      expect(store.calls.where((x) => x.startsWith('buy')), isEmpty);
    });

    test('web route opens the handoff in the browser and never touches the '
        'store', () async {
      zinc.route = 'web';
      final c = buyer();
      await c.load();

      expect(await c.buy('pro'), BillingEnd.webOpened);
      expect(zinc.launched.single.toString(), 'https://portal.test/handoff');
      expect(store.calls.where((x) => x != 'signIn:user-1'), isEmpty);
    });

    test('a second paid source is refused before the store opens', () async {
      zinc.conflict = true;
      final c = buyer();
      await c.load();

      expect(await c.buy('pro'), BillingEnd.conflict);
      expect(
        store.calls.where((x) => x == 'sync' || x.startsWith('buy')),
        isEmpty,
      );
    });

    test('a changed price stops the purchase', () async {
      final c = buyer();
      await c.load();
      store.price = r'S$7.48';

      expect(
        await c.buy('pro', shownPrice: r'S$6.98'),
        BillingEnd.priceChanged,
      );
      expect(store.calls.where((x) => x.startsWith('buy')), isEmpty);
      expect(zinc.updates, ['closed']);
    });

    test('Ask to Buy tells zinc the purchase is pending', () async {
      store.onBuy = () => const StoreResult(StoreOutcome.pending);
      final c = buyer();
      await c.load();

      expect(await c.buy('pro'), BillingEnd.pending);
      expect(zinc.updates, ['pending']);
    });

    test('Android: a cancel closes the checkout', () async {
      store.onBuy = () => const StoreResult(StoreOutcome.cancelled);
      final c = buyer(ios: false);
      await c.load();

      expect(await c.buy('pro'), BillingEnd.cancelled);
      expect(zinc.updates, ['closed']);
    });

    test('iPhone: a cancel when the Apple account already pays is '
        'confirmed by zinc', () async {
      store.onBuy = () {
        zinc.storeHas = 'pro';
        return const StoreResult(StoreOutcome.cancelled);
      };
      final c = buyer();
      await c.load();

      expect(await c.buy('pro'), BillingEnd.confirmed);
    });

    test(
      'a store problem is "not sure", and the checkout stays open',
      () async {
        store.onBuy = () => const StoreResult(StoreOutcome.unsure);
        final c = buyer();
        await c.load();

        expect(await c.buy('pro'), BillingEnd.unsure);
        expect(zinc.updates, isEmpty);
      },
    );

    test('a store account that pays for another LazyTax account', () async {
      store.syncOutcome = StoreOutcome.otherAccount;
      final c = buyer();
      await c.load();

      expect(await c.buy('pro'), BillingEnd.otherAccount);
      expect(store.calls.where((x) => x.startsWith('buy')), isEmpty);
    });

    test(
      'Android downgrade replaces the old product at the next renewal',
      () async {
        zinc.storeHas = 'ultimate';
        store.onBuy = () {
          zinc.nextTier = 'pro';
          return const StoreResult(StoreOutcome.purchased, {'ultimate'});
        };
        final c = buyer(ios: false);
        await c.load();

        expect(await c.changePlan('pro'), BillingEnd.confirmed);
        expect(
          store.calls,
          contains('buy:pro_monthly from ultimate_monthly deferred'),
        );
      },
    );
  });

  test('RevenueCat errors map to what the screens say', () {
    expect(
      RevenueCatBilling.outcomeOf(PurchasesErrorCode.purchaseCancelledError),
      StoreOutcome.cancelled,
    );
    expect(
      RevenueCatBilling.outcomeOf(PurchasesErrorCode.paymentPendingError),
      StoreOutcome.pending,
    );
    expect(
      RevenueCatBilling.outcomeOf(PurchasesErrorCode.storeProblemError),
      StoreOutcome.unsure,
    );
    expect(
      RevenueCatBilling.outcomeOf(PurchasesErrorCode.networkError),
      StoreOutcome.unsure,
    );
    expect(
      RevenueCatBilling.outcomeOf(PurchasesErrorCode.receiptAlreadyInUseError),
      StoreOutcome.otherAccount,
    );
    expect(
      RevenueCatBilling.outcomeOf(PurchasesErrorCode.purchaseNotAllowedError),
      StoreOutcome.failed,
    );
  });

  test('openPortal launches the https magic link externally', () async {
    final launched = <Uri>[];
    final c = controller(
      repo((req) async {
        expect(req.url.path, '/api/v1.0/Auth/web-handoff');
        final body = jsonDecode(req.body) as Map<String, Object?>;
        expect(body['platform'], 'ios');
        expect(body['storefront'], 'US');
        return http.Response(
          jsonEncode({
            'url': 'https://portal.test/auth/handoff?one_time_token=abc',
            'expiresInSeconds': 300,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      launcher: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    await c.openPortal();

    expect(launched, hasLength(1));
    expect(launched.single.scheme, 'https');
    expect(c.openError, isNull);
    expect(c.opening, isFalse);
  });

  test('openPortal refuses a non-https url and never launches', () async {
    final launched = <Uri>[];
    final c = controller(
      repo(
        (req) async => http.Response(
          jsonEncode({'url': 'javascript:alert(1)', 'expiresInSeconds': 300}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
      launcher: (uri) async {
        launched.add(uri);
        return true;
      },
    );

    await c.openPortal();

    expect(launched, isEmpty);
    expect(c.openError, isA<Problem>());
  });

  test('openPortal surfaces a 403 handoff-not-available Problem', () async {
    final c = controller(
      repo(
        (req) async => http.Response(
          jsonEncode({
            'title': 'Handoff Not Available',
            'status': 403,
            'type': 'handoff_not_available',
          }),
          403,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );

    await c.openPortal();

    expect(c.openError, isA<Problem>());
    expect(c.openError!.status, 403);
  });

  test('openPortal reports a launcher failure', () async {
    final c = controller(
      repo(
        (req) async => http.Response(
          jsonEncode({
            'url': 'https://portal.test/auth/handoff?one_time_token=abc',
            'expiresInSeconds': 300,
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
      launcher: (_) async => false,
    );

    await c.openPortal();

    expect(c.openError, isA<Problem>());
  });
}

http.Response _json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

const _plans = [
  {
    'key': 'free',
    'priceCents': 0,
    'currency': 'USD',
    'habitsMax': 5,
    'habitsUnlimited': false,
    'skipsMonthly': 3,
    'vacationWindowsYearly': 0,
    'freezeBase': 0,
  },
  {
    'key': 'pro',
    'priceCents': 499,
    'currency': 'USD',
    'habitsMax': 15,
    'habitsUnlimited': false,
    'skipsMonthly': 5,
    'vacationWindowsYearly': 2,
    'freezeBase': 3,
    'storeProductId': 'pro_monthly',
    'storeBasePlanId': 'monthly',
  },
  {
    'key': 'ultimate',
    'priceCents': 799,
    'currency': 'USD',
    'habitsUnlimited': true,
    'skipsMonthly': 10,
    'vacationWindowsYearly': 5,
    'freezeBase': 5,
    'storeProductId': 'ultimate_monthly',
    'storeBasePlanId': 'monthly',
  },
];

Object? _routeDefault(
  http.Request req, {
  required String variant,
  List<String>? actions,
}) {
  final path = req.url.path;
  if (path.endsWith('/plans')) return _plans;
  if (path.endsWith('/cta')) {
    return {'variant': variant, 'tier': 'free', 'allowedActions': ?actions};
  }
  return {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'};
}

/// zinc for the purchase tests: CTA store, a checkout, and a plan that turns
/// paid once the store has it ([storeHas]).
class _Zinc {
  String route = 'store';
  bool conflict = false;
  String? storeHas;
  String? nextTier;
  Map<String, Object?>? checkoutBody;
  final updates = <String>[];
  final launched = <Uri>[];

  Map<String, Object?> get _status => storeHas == null
      ? {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'}
      : {
          'tier': storeHas,
          'planTier': storeHas,
          'nextTier': nextTier,
          'cancelAtPeriodEnd': false,
          'state': 'active',
          'source': 'google',
          'hasAccess': true,
          'autoRenew': true,
          'renewsAt': '2027-01-22T00:00:00Z',
        };

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path;
    if (path.endsWith('/plans')) return _json(_plans);
    if (path.endsWith('/cta')) {
      return _json({
        'variant': storeHas == null ? 'store' : 'manage',
        'tier': storeHas ?? 'free',
        'allowedActions': storeHas == null
            ? ['checkout_store', 'restore']
            : ['manage_store', 'change_plan', 'restore'],
      });
    }
    if (path.endsWith('/checkout')) {
      checkoutBody = jsonDecode(req.body) as Map<String, Object?>;
      if (conflict) {
        return _json({
          'type':
              'https://zinc.test/docs/pichu/alcohol/zinc/api/v1/billing_source_conflict',
          'title': 'Billing source conflict',
          'status': 409,
        }, 409);
      }
      final tier = checkoutBody!['tier'];
      return _json({
        'attemptId': '00000000-0000-0000-0000-000000000001',
        'route': route,
        'tier': tier,
        'storeProductId': route == 'store' ? '${tier}_monthly' : null,
        'storeBasePlanId': route == 'store' ? 'monthly' : null,
        'handoffUrl': route == 'web' ? 'https://portal.test/handoff' : null,
        'priceCents': 499,
        'currency': 'USD',
      });
    }
    if (path.contains('/checkout/')) {
      updates.add((jsonDecode(req.body) as Map)['result'] as String);
      return _json(_status);
    }
    return _json(_status);
  }
}

class _Store implements StoreBilling {
  final _Zinc zinc;
  _Store(this.zinc);

  final calls = <String>[];
  String price = r'S$6.98';
  Set<String> syncEntitlements = {};
  StoreOutcome syncOutcome = StoreOutcome.purchased;
  StoreResult Function() onBuy = () => const StoreResult(StoreOutcome.failed);
  String? signInError;
  Object? pricesError;
  Set<String>? stocked;

  @override
  String get company => 'Apple';

  @override
  String? get lastError => signInError;

  @override
  Future<bool> signIn(String userId) async {
    calls.add('signIn:$userId');
    return signInError == null;
  }

  @override
  Future<Map<String, StorePrice>> prices(
    List<({String productId, String? basePlanId})> products,
  ) async {
    if (pricesError case final e?) throw e;
    return {
      for (final p in products)
        if (stocked?.contains(p.productId) ?? true)
          p.productId: StorePrice(
            productId: p.productId,
            text: price,
            amount: 6.98,
            currency: 'SGD',
          ),
    };
  }

  @override
  Future<StoreResult> sync() async {
    calls.add('sync');
    return StoreResult(syncOutcome, syncEntitlements);
  }

  @override
  Future<StoreResult> buy(
    String productId, {
    String? basePlanId,
    String? replacing,
    bool deferred = false,
  }) async {
    calls.add(
      'buy:$productId'
      '${replacing == null ? '' : ' from $replacing'}'
      '${deferred ? ' deferred' : ''}',
    );
    return onBuy();
  }

  @override
  Future<StoreResult> restore() async =>
      const StoreResult(StoreOutcome.purchased);

  @override
  Future<Uri> manageUrl() async =>
      Uri.parse('https://apps.apple.com/account/subscriptions');
}
