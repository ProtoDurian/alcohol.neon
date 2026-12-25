import 'dart:convert';
import 'dart:io';

import 'package:alcohol_neon/data/subscription_repository.dart';
import 'package:alcohol_neon/features/profile/plan_stage.dart';
import 'package:alcohol_neon/features/subscription/hint_store.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Me's plan stage (plan hint option E): the sign follows zinc's plan, the
/// numbers follow zinc's plans, and Free's hint follows days of use, what
/// the app may sell, and "Not now".
class _Storefront implements StorefrontService {
  @override
  Future<StorefrontInfo> resolve() async =>
      const StorefrontInfo(platform: 'ios', countryCode: 'SG');
}

// Not the mockup's numbers: the copy must come from here.
const _plans = [
  {
    'key': 'free',
    'priceCents': 0,
    'habitsMax': 4,
    'habitsUnlimited': false,
    'skipsMonthly': 3,
    'vacationWindowsYearly': 0,
    'freezeBase': 0,
  },
  {
    'key': 'pro',
    'priceCents': 499,
    'habitsMax': 12,
    'habitsUnlimited': false,
    'skipsMonthly': 6,
    'vacationWindowsYearly': 2,
    'freezeBase': 3,
    'features': ['proof.strava'],
  },
  {
    'key': 'ultimate',
    'priceCents': 799,
    'habitsUnlimited': true,
    'skipsMonthly': 1,
    'vacationWindowsYearly': 5,
    'freezeBase': 5,
    'features': ['proof.strava'],
  },
];

SubscriptionController _controller(String tier, {bool canBuy = true}) {
  final repo = SubscriptionRepository(
    ApiClient(
      baseUrl: Uri.parse('https://zinc.test'),
      tokenProvider: () async => 'token',
      client: MockClient((req) async {
        final path = req.url.path;
        final body = path.endsWith('/plans')
            ? _plans
            : path.endsWith('/cta')
            ? {
                'variant': canBuy ? 'web' : 'neutral',
                'tier': tier,
                'allowedActions': canBuy ? ['checkout_web'] : <String>[],
              }
            : path.endsWith('/downgrade-preview')
            ? {'tier': tier, 'habits': []}
            : {'tier': tier, 'cancelAtPeriodEnd': false, 'state': 'none'};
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
    storefront: _Storefront(),
    userId: 'user-1',
    launcher: (_) async => true,
  );
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('hints'));
  tearDown(() => dir.deleteSync(recursive: true));

  HintStore store() => HintStore('user-1', directory: () async => dir);

  Future<SubscriptionController> pump(
    WidgetTester tester,
    String tier, {
    int days = 12,
    bool canBuy = true,
    String? name = 'Alex',
    HintStore? hints,
  }) async {
    final c = _controller(tier, canBuy: canBuy);
    await tester.runAsync(c.loadStatus);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(16, 80, 16, 0),
            child: PlanStage(
              controller: c,
              store: hints ?? store(),
              name: name,
              daysUsed: days,
              child: const SizedBox(height: 90, child: Text('card')),
            ),
          ),
        ),
      ),
    );
    // The hint waits for the file and zinc's CTA, off the fake clock.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    return c;
  }

  testWidgets('Free after 7 days: the hint names the next plan\'s habits', (
    tester,
  ) async {
    await pump(tester, 'free');
    expect(find.bySemanticsLabel('Free plan'), findsOneWidget);
    expect(find.text('Want room for 12 habits?'), findsOneWidget);
    expect(find.text('See Pro'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('Free before 7 days shows the sign and no hint', (tester) async {
    await pump(tester, 'free', days: 6);
    expect(find.bySemanticsLabel('Free plan'), findsOneWidget);
    expect(find.textContaining('Want room'), findsNothing);
  });

  testWidgets('Free where the app may not sell shows no hint', (tester) async {
    await pump(tester, 'free', canBuy: false);
    expect(find.bySemanticsLabel('Free plan'), findsOneWidget);
    expect(find.textContaining('Want room'), findsNothing);
  });

  testWidgets('Not now hides the hint, and it stays hidden', (tester) async {
    final hints = store();
    await pump(tester, 'free', hints: hints);
    await tester.tap(find.text('Not now'));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.textContaining('Want room'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, 'free', hints: store());
    expect(find.textContaining('Want room'), findsNothing);
  });

  testWidgets('Pro and Ultimate thank you with their perks from zinc', (
    tester,
  ) async {
    await pump(tester, 'pro');
    expect(find.bySemanticsLabel('Pro plan'), findsOneWidget);
    expect(find.text('Thank you, Alex!'), findsOneWidget);
    expect(
      find.text('Up to 12 habits, 6 skips a month and Strava.'),
      findsOneWidget,
    );
    expect(find.textContaining('Want room'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, 'ultimate', name: null);
    expect(find.bySemanticsLabel('Ultimate plan'), findsOneWidget);
    expect(find.text('Thank you!'), findsOneWidget);
    expect(
      find.text('No habit limit, 1 skip a month and Strava.'),
      findsOneWidget,
    );
  });

  testWidgets('An unknown plan shows the card alone', (tester) async {
    await pump(tester, 'platinum');
    expect(find.text('card'), findsOneWidget);
    expect(find.byType(PlanSign), findsNothing);
    expect(find.textContaining('Thank you'), findsNothing);
  });

  test('Not now: 30 days away the first time, for good the second', () async {
    final hints = store();
    final day = DateTime(2027, 1, 1);
    const key = PlanStage.hintKey;
    expect(await hints.due(key, day), isTrue);

    await hints.notNow(key, day);
    expect(await hints.due(key, day.add(const Duration(days: 29))), isFalse);
    final back = day.add(const Duration(days: 30));
    expect(await hints.due(key, back), isTrue);
    // Saved on the phone, for this user only.
    expect(await store().due(key, day.add(const Duration(days: 1))), isFalse);
    expect(
      await HintStore('user-2', directory: () async => dir).due(key, day),
      isTrue,
    );

    await hints.notNow(key, back);
    expect(
      await store().due(key, back.add(const Duration(days: 400))),
      isFalse,
    );
  });
}
