// Wisp's plan note on an all-done Today: Free's upgrade note (after 7 days,
// at most once in 30, gone for good after the second "Not now", only where
// the phone may sell), its words from zinc's plan data, and the one-time
// thank-you on Pro and Ultimate.
import 'dart:convert';

import 'package:alcohol_neon/data/subscription_repository.dart';
import 'package:alcohol_neon/features/subscription/billing_notices.dart';
import 'package:alcohol_neon/features/subscription/plan_hint.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Storefront implements StorefrontService {
  @override
  Future<StorefrontInfo> resolve() async =>
      const StorefrontInfo(platform: 'ios', countryCode: 'US');
}

Map<String, Object?> _plan(
  String key,
  int cents,
  int? habits,
  List<String> features,
) => {
  'key': key,
  'priceCents': cents,
  'currency': 'USD',
  'habitsMax': habits,
  'habitsUnlimited': habits == null,
  'skipsMonthly': 3,
  'vacationWindowsYearly': 0,
  'freezeBase': 2,
  'features': features,
};

/// zinc with the user on [tier]; [sell] lets this phone sell.
SubscriptionController _controller(
  String tier, {
  bool sell = true,
  bool freeStrava = false,
}) {
  final client = MockClient((req) async {
    final path = req.url.path;
    Object? body;
    if (path.endsWith('/plans')) {
      body = [
        _plan('free', 0, 5, [if (freeStrava) 'proof.strava']),
        _plan('pro', 499, 15, ['proof.strava']),
        _plan('ultimate', 799, null, ['proof.strava']),
      ];
    } else if (path.endsWith('/cta')) {
      body = {
        'variant': sell ? 'web' : 'neutral',
        'tier': tier,
        'allowedActions': [if (sell) 'checkout_web'],
      };
    } else {
      body = tier == 'free'
          ? {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'}
          : {
              'tier': tier,
              'planTier': tier,
              'cancelAtPeriodEnd': false,
              'state': 'active',
              'hasAccess': true,
              'autoRenew': true,
            };
    }
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
    );
  });
  return SubscriptionController(
    repository: SubscriptionRepository(
      ApiClient(
        baseUrl: Uri.parse('https://zinc.test'),
        tokenProvider: () async => 'token',
        client: client,
      ),
    ),
    storefront: _Storefront(),
    userId: 'user-1',
  );
}

void main() {
  setUp(() {
    PlanHint.reset();
    BillingNoticeMemory.instance.forget();
  });

  Future<void> show(
    WidgetTester tester,
    SubscriptionController c, {
    int days = 7,
    DateTime? on,
    bool fresh = true,
  }) async {
    // A new note each time, as on a new Today.
    if (fresh) await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PlanHint(
            user: 'user-1',
            daysUsed: days,
            controller: c,
            today: on ?? DateTime(2026, 12, 25),
          ),
        ),
      ),
    );
    // zinc's fake and the saved notes answer in real time.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  final free = find.text('Nice work today!');

  testWidgets('Free, after 7 days: what Pro gives, from zinc\'s plans, with '
      'See Pro and Not now', (tester) async {
    await show(tester, _controller('free'), days: 6);
    expect(free, findsNothing);

    await show(tester, _controller('free'));
    expect(free, findsOneWidget);
    expect(
      find.text('You’re on the Free plan. Pro gives you 15 habits and Strava.'),
      findsOneWidget,
    );
    expect(find.text('See Pro'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('a cold start: the note waits for the visits to load', (
    tester,
  ) async {
    final c = _controller('free');
    await show(tester, c, days: 0);
    expect(free, findsNothing);
    await show(tester, c, days: 40, fresh: false);
    expect(free, findsOneWidget);
  });

  testWidgets('Strava already on Free: the note leaves it out', (tester) async {
    await show(tester, _controller('free', freeStrava: true));
    expect(
      find.text('You’re on the Free plan. Pro gives you 15 habits.'),
      findsOneWidget,
    );
  });

  testWidgets('where the phone may not sell, no upgrade note', (tester) async {
    await show(tester, _controller('free', sell: false));
    expect(free, findsNothing);
  });

  testWidgets('Not now: gone for 30 days; the second time, for good', (
    tester,
  ) async {
    final day = DateTime(2026, 12, 25);
    await show(tester, _controller('free'), on: day);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(free, findsNothing);

    Future<bool> shows(int after) async {
      PlanHint.reset();
      await show(
        tester,
        _controller('free'),
        on: day.add(Duration(days: after)),
      );
      return free.evaluate().isNotEmpty;
    }

    expect(await shows(0), isFalse);
    expect(await shows(29), isFalse);
    expect(await shows(30), isTrue);
    // Ignored, it stays the rest of that day.
    expect(await shows(30), isTrue);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(await shows(60), isFalse);
    expect(await shows(400), isFalse);
  });

  testWidgets('Pro: a thank-you that shows once, closed with OK', (
    tester,
  ) async {
    final day = DateTime(2026, 12, 25);
    await show(tester, _controller('pro'), days: 1, on: day);
    expect(find.text('Thank you!'), findsOneWidget);
    expect(
      find.text('You’re on Pro now. Your plan helps keep LazyTax going.'),
      findsOneWidget,
    );
    // Not closed: the next day it doesn't come back.
    PlanHint.reset();
    await show(
      tester,
      _controller('pro'),
      on: day.add(const Duration(days: 1)),
    );
    expect(find.text('Thank you!'), findsNothing);

    // A new plan gets its own thank-you; OK ends it.
    PlanHint.reset();
    await show(tester, _controller('ultimate'), on: day);
    expect(find.textContaining('You’re on Ultimate now.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Thank you!'), findsNothing);
    PlanHint.reset();
    await show(tester, _controller('ultimate'), on: day);
    expect(find.text('Thank you!'), findsNothing);
  });

  testWidgets('a plan this app doesn\'t know: nothing', (tester) async {
    await show(tester, _controller('family'));
    expect(find.byType(Text), findsNothing);
  });
}
