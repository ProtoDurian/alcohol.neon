import 'dart:convert';

import 'package:alcohol_neon/data/subscription_repository.dart';
import 'package:alcohol_neon/features/subscription/billing_status.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/features/subscription/subscription_view.dart';
import 'package:alcohol_neon/generated/zinc/models/subscription_res.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:alcohol_neon/widgets/paper_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The Subscription page's billing rules: what it may offer follows zinc's
/// CTA, and each plan state shows its one notice.
class _FakeStorefront implements StorefrontService {
  @override
  Future<StorefrontInfo> resolve() async =>
      const StorefrontInfo(platform: 'ios', countryCode: 'SG');
}

const _plans = [
  {
    'key': 'free',
    'priceCents': 0,
    'habitsMax': 5,
    'habitsUnlimited': false,
    'skipsMonthly': 3,
    'vacationWindowsYearly': 0,
    'freezeBase': 0,
  },
  {
    'key': 'pro',
    'priceCents': 499,
    'habitsMax': 15,
    'habitsUnlimited': false,
    'skipsMonthly': 5,
    'vacationWindowsYearly': 2,
    'freezeBase': 3,
    'features': ['proof.strava'],
    'storeProductId': 'pro_monthly',
  },
  {
    'key': 'ultimate',
    'priceCents': 799,
    'habitsUnlimited': true,
    'skipsMonthly': 10,
    'vacationWindowsYearly': 5,
    'freezeBase': 5,
    'features': ['proof.strava'],
    'storeProductId': 'ultimate_monthly',
  },
];

SubscriptionController _controller({
  required Map<String, Object?> cta,
  required Map<String, Object?> status,
}) {
  final repo = SubscriptionRepository(
    ApiClient(
      baseUrl: Uri.parse('https://zinc.test'),
      tokenProvider: () async => 'token',
      client: MockClient((req) async {
        final path = req.url.path;
        final body = path.endsWith('/plans')
            ? _plans
            : path.endsWith('/cta')
            ? cta
            : path.endsWith('/downgrade-preview')
            ? {'tier': 'free', 'habitsMax': 5, 'habits': []}
            : status;
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    ),
  );
  return SubscriptionController(
    repository: repo,
    storefront: _FakeStorefront(),
    userId: 'user-1',
    launcher: (_) async => true,
  );
}

Future<void> _pump(WidgetTester tester, SubscriptionController c) async {
  await c.load();
  // Tall enough for the whole page: the list builds lazily.
  tester.view.physicalSize = const Size(1170, 6000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: SubscriptionView(controller: c)));
  await tester.pump();
}

Map<String, Object?> _paid({
  required String source,
  String state = 'active',
  bool autoRenew = true,
  Map<String, Object?> more = const {},
}) => {
  'tier': state == 'active' || state == 'grace' ? 'pro' : 'free',
  'planTier': 'pro',
  'cancelAtPeriodEnd': !autoRenew,
  'source': source,
  'state': state,
  'hasAccess': state == 'active' || state == 'grace',
  'autoRenew': autoRenew,
  'renewsAt': autoRenew && state == 'active' ? '2027-01-22T00:00:00Z' : null,
  'accessEndsAt': autoRenew ? null : '2027-01-22T00:00:00Z',
  ...more,
};

void main() {
  testWidgets('neutral renders no button and no steering copy', (tester) async {
    final c = _controller(
      cta: {'variant': 'neutral', 'tier': 'free', 'allowedActions': []},
      status: {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'},
    );
    await _pump(tester, c);

    expect(find.byType(PaperButton), findsNothing);
    for (final banned in ['subscribe', 'web', 'browser', 'cheap', 'price']) {
      expect(
        find.textContaining(RegExp(banned, caseSensitive: false)),
        findsNothing,
        reason: '"$banned" is steering copy',
      );
    }
    expect(find.text("You're on Free"), findsOneWidget);
    c.dispose();
  });

  testWidgets('a store CTA offers See plans to a free user', (tester) async {
    final c = _controller(
      cta: {
        'variant': 'store',
        'tier': 'free',
        'allowedActions': ['checkout_store', 'restore'],
      },
      status: {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'},
    );
    await _pump(tester, c);
    expect(find.widgetWithText(PaperButton, 'See plans'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    c.dispose();
  });

  testWidgets('paid through Apple: change plan, manage in the App Store, '
      'restore', (tester) async {
    final c = _controller(
      cta: {
        'variant': 'manage',
        'tier': 'pro',
        'source': 'apple',
        'allowedActions': ['manage_store', 'change_plan', 'restore'],
      },
      status: _paid(source: 'apple'),
    );
    await _pump(tester, c);
    expect(find.text("You're on Pro!"), findsOneWidget);
    expect(find.text('Renews on 22 January 2027'), findsOneWidget);
    expect(find.text('You pay through Apple.'), findsOneWidget);
    expect(find.widgetWithText(PaperButton, 'Change plan'), findsOneWidget);
    expect(
      find.widgetWithText(PaperButton, 'Manage or cancel'),
      findsOneWidget,
    );
    expect(find.text('Restore'), findsOneWidget);
    c.dispose();
  });

  testWidgets('a web plan outside the US iPhone can only cancel: no web '
      'link and no plan change (4.4)', (tester) async {
    final c = _controller(
      cta: {
        'variant': 'manage',
        'tier': 'pro',
        'source': 'web',
        'allowedActions': ['cancel_in_app', 'restore'],
      },
      status: _paid(source: 'web'),
    );
    await _pump(tester, c);
    expect(find.text('You subscribed on the web.'), findsOneWidget);
    expect(find.widgetWithText(PaperButton, 'See plans'), findsOneWidget);
    expect(find.text('Cancel subscription'), findsOneWidget);
    expect(find.text('Manage subscription'), findsNothing);
    expect(find.text('Change plan'), findsNothing);
    expect(find.textContaining('browser'), findsNothing);
    c.dispose();
  });

  testWidgets('US iPhone web plan manages in the browser (4.3)', (
    tester,
  ) async {
    final c = _controller(
      cta: {
        'variant': 'manage',
        'tier': 'pro',
        'source': 'web',
        'allowedActions': ['manage_web', 'restore'],
      },
      status: _paid(source: 'web'),
    );
    await _pump(tester, c);
    expect(find.text('You pay on the web.'), findsOneWidget);
    expect(find.text('Manage subscription'), findsOneWidget);
    expect(find.text('Cancel subscription'), findsNothing);
    c.dispose();
  });

  testWidgets('a store payment failed: plan works until grace ends (8.2)', (
    tester,
  ) async {
    final c = _controller(
      cta: {
        'variant': 'manage',
        'tier': 'pro',
        'allowedActions': ['manage_store', 'change_plan', 'restore'],
      },
      status: _paid(
        source: 'google',
        state: 'grace',
        more: {'accessEndsAt': '2026-12-29T00:00:00Z'},
      ),
    );
    await _pump(tester, c);
    expect(find.text('Payment failed'), findsOneWidget);
    expect(
      find.text(
        'You can still use Pro until 29 December. Update your payment '
        'method to keep it.',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(PaperButton, 'Update payment method'),
      findsOneWidget,
    );
    c.dispose();
  });

  testWidgets('cancelled in the store: until the end date, then Free (6.1)', (
    tester,
  ) async {
    final c = _controller(
      cta: {
        'variant': 'manage',
        'tier': 'pro',
        'allowedActions': ['manage_store', 'change_plan', 'restore'],
      },
      status: _paid(source: 'apple', autoRenew: false),
    );
    await _pump(tester, c);
    expect(find.text('Until 22 January 2027'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(
      find.text('You have Pro until 22 January. Then you go to Free.'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(PaperButton, 'Turn renewal back on'),
      findsOneWidget,
    );
    expect(find.text('Strava stops ticking habits'), findsOneWidget);
    c.dispose();
  });

  testWidgets('the store is retrying: Free for now, and no See plans (8.4)', (
    tester,
  ) async {
    final c = _controller(
      cta: {
        'variant': 'store',
        'tier': 'free',
        'allowedActions': ['checkout_store', 'restore'],
      },
      status: _paid(source: 'apple', state: 'retrying'),
    );
    await _pump(tester, c);
    expect(find.text("You're on Free"), findsOneWidget);
    expect(find.text('Apple is retrying your payment'), findsOneWidget);
    expect(
      find.text('You’re on Free for now. Don’t subscribe again.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(PaperButton, 'See plans'), findsNothing);
    c.dispose();
  });

  group('notice', () {
    BillingStatus status(Map<String, Object?> json) =>
        BillingStatus.from(SubscriptionRes.fromJson(json));

    test('each plan state has its own notice', () {
      expect(
        status(_paid(source: 'web', state: 'grace')).notice(webLink: false),
        PlanNotice.webPaymentFailed,
      );
      expect(
        status(_paid(source: 'web', state: 'grace')).notice(webLink: true),
        PlanNotice.paymentFailed,
      );
      expect(
        status(_paid(source: 'google', state: 'paused')).notice(webLink: false),
        PlanNotice.paused,
      );
      expect(
        status(
          _paid(source: 'google', more: {'pauseAt': '2027-01-22T00:00:00Z'}),
        ).notice(webLink: false),
        PlanNotice.pauseBooked,
      );
      expect(
        status(
          _paid(
            source: 'apple',
            state: 'ended',
            more: {'endReason': 'refunded'},
          ),
        ).notice(webLink: false),
        PlanNotice.refunded,
      );
      expect(
        status(
          _paid(source: 'apple', more: {'nextTier': 'free'}),
        ).notice(webLink: false),
        PlanNotice.changeBooked,
      );
      expect(
        status(
          _paid(source: 'apple', more: {'supportRequired': true}),
        ).notice(webLink: false),
        PlanNotice.conflict,
      );
    });

    test('an older zinc without state reads a paid tier as active', () {
      final s = status({'tier': 'pro', 'cancelAtPeriodEnd': false});
      expect(s.state, BillingState.active);
      expect(s.hasAccess, isTrue);
      expect(s.source, BillingSource.web);
      expect(s.notice(webLink: true), PlanNotice.none);
    });
  });
}
