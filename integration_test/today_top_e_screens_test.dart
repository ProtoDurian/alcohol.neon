// Today's top in layout E ("Wisp on a branch") and Wisp's plan note, for
// side-by-side checks with the approved mockups, in light and dark:
// - Today: one left, three left, all done and a new user's day 1, with 3
//   friends, from a fake zinc (no account).
// - The plan note on an all-done Today: Free (after 7 days) and Pro.
// - The top alone at 1, 128 and 10,000 visit days (the phone keeps 400
//   days of visits, so Today itself can't reach 10,000).
// Android: gh workflow run android-e2e.yaml -f test=integration_test/today_top_e_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/today_top_e_screens_test.dart --flavor pichu
import 'dart:convert';
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/date_format.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/dashboard/today_top.dart';
import 'package:alcohol_neon/features/dashboard/row_hint.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/subscription/billing_notices.dart';
import 'package:alcohol_neon/features/subscription/plan_hint.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/features/visit/visit_controller.dart';
import 'package:alcohol_neon/features/visit/visit_streak.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

/// The mockup's friends: name, done, scheduled.
const _friends = [('Mei', 5, 5), ('Jim', 3, 5), ('Kai', 0, 4)];

/// The mockup's habits and their times.
const _habits = {
  'Read': '21:00:00',
  'Walk': '18:00:00',
  'Stretch': '19:00:00',
  'Water': '22:00:00',
  'Journal': '22:30:00',
};

const _plans = [
  {
    'key': 'free',
    'priceCents': 0,
    'habitsMax': 5,
    'habitsUnlimited': false,
    'skipsMonthly': 3,
    'vacationWindowsYearly': 0,
    'freezeBase': 2,
    'features': ['stake.money', 'stake.friends'],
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
    'features': ['proof.strava', 'stake.money', 'stake.friends'],
  },
  {
    'key': 'ultimate',
    'priceCents': 799,
    'currency': 'USD',
    'habitsMax': null,
    'habitsUnlimited': true,
    'skipsMonthly': 10,
    'vacationWindowsYearly': 5,
    'freezeBase': 5,
    'features': ['proof.strava', 'stake.money', 'stake.friends'],
  },
];

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';
  var converted = false;

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> snap(String name) async {
    if (Platform.isAndroid && !converted) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
    }
    await binding.takeScreenshot('e-$name-$platform');
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
  });

  setUp(() {
    // Android turns the surface into an image once per test.
    converted = false;
    // The Android emulator runs with animations off, which Flutter reads as
    // Reduce Motion: turn them back on, so Wisp is shot alive.
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: false);
  });
  tearDown(binding.platformDispatcher.clearAccessibilityFeaturesTestValue);

  Future<void> today(
    WidgetTester tester,
    String name,
    ThemeMode mode, {
    required int left,
    required int total,
    required int days,
    bool friends = true,
    String? tier,
    String? note,
  }) async {
    // A fresh phone each time: no visits or notes saved by the last shot.
    final dir = (await getApplicationSupportDirectory()).path;
    for (final f in ['visits.json', 'billing_notices.json']) {
      final file = File('$dir/$f');
      if (await file.exists()) await file.delete();
    }
    VisitLanding.resetPlayed();
    PlanHint.reset();
    BillingNoticeMemory.instance.forget();
    RowHint.instance.dismiss();
    // The ones left first, as in the mockup: Read; or Walk, Stretch, Read.
    final todo = left == 3 ? ['Walk', 'Stretch', 'Read'] : ['Read'];
    final names = [
      ...todo.take(left),
      ..._habits.keys.where((n) => !todo.take(left).contains(n)),
    ].take(total).toList();
    final h = SessionHarness(
      respond: (r) async {
        final path = r.url.path;
        if (path.endsWith('/overview')) {
          return jsonResponse({
            ...overviewBody(),
            'habits': [
              for (final (i, name) in names.indexed)
                {
                  ...overviewHabit(
                    'h$i',
                    name,
                    status: i < left ? 'not_applicable' : 'succeeded',
                  ),
                  'notificationTime': _habits[name],
                },
            ],
          });
        }
        if (path.endsWith('/Friend/user-1/today')) {
          return jsonResponse([
            {
              'userId': 'user-1',
              'username': 'me',
              'isSelf': true,
              'date': '2026-12-25',
              'doneCount': total - left,
              'scheduledCount': total,
            },
            if (friends)
              for (final (i, (n, d, due)) in _friends.indexed)
                {
                  'userId': 'f$i',
                  'username': n,
                  'isSelf': false,
                  'date': '2026-12-25',
                  'doneCount': d,
                  'scheduledCount': due,
                },
          ]);
        }
        if (path.contains('/Visit/')) {
          // Today's visit (the app's own date) makes the run [days] long.
          final today = r.method == 'POST'
              ? tryParseStandardDate(jsonDecode(r.body)['date'] as String)!
              : null;
          final last = today ?? DateTime.now().add(const Duration(days: -1));
          String day(int ago) =>
              formatStandardDate(last.subtract(Duration(days: ago)));
          return jsonResponse({
            'current': today != null ? days : days - 1,
            'best': days,
            'today': today != null ? day(0) : null,
            'lastVisit': day(0),
            'previousVisit': days == 1 ? null : day(1),
          });
        }
        if (path.endsWith('/Subscription/plans')) return jsonResponse(_plans);
        if (path.contains('/Subscription/') && path.endsWith('/cta')) {
          // The plan note shots may sell; the others can't, so no note.
          return jsonResponse({
            'variant': note == null ? 'neutral' : 'web',
            'tier': tier ?? 'free',
            'allowedActions': [if (note != null) 'checkout_web'],
          });
        }
        if (path.contains('/Subscription/')) {
          return jsonResponse(
            tier == null
                ? {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'}
                : {
                    'tier': tier,
                    'planTier': tier,
                    'cancelAtPeriodEnd': false,
                    'state': 'active',
                    'source': 'web',
                    'hasAccess': true,
                    'autoRenew': true,
                    'renewsAt': '2027-01-25T00:00:00Z',
                  },
          );
        }
        return null;
      },
    );
    await h.start();
    final links = NfcDeepLinkService(links: () => const Stream.empty());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: h.session),
          ChangeNotifierProvider<AuthService>.value(value: h.auth),
          ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          navigatorObservers: [routeObserver],
          home: const DashboardView(),
        ),
      ),
    );
    // The butterfly lands in 2.5 s; the plan note waits for zinc.
    await wait(tester, 5000);
    expect(find.byType(TodayTop), findsOneWidget);
    if (note != null) expect(find.text(note), findsOneWidget);
    await snap('$name-${mode.name}');
    await tester.pumpWidget(const SizedBox.shrink());
    await wait(tester, 300);
    links.dispose();
    h.dispose();
  }

  testWidgets('Today top E', (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await today(tester, 'one', mode, left: 1, total: 5, days: 40);
      await today(tester, 'three', mode, left: 3, total: 5, days: 40);
      await today(tester, 'done', mode, left: 0, total: 5, days: 40);
      await today(
        tester,
        'day1',
        mode,
        left: 1,
        total: 1,
        days: 1,
        friends: false,
      );
      await today(
        tester,
        'free',
        mode,
        left: 0,
        total: 5,
        days: 40,
        note: 'Nice work today!',
      );
      await today(
        tester,
        'pro',
        mode,
        left: 0,
        total: 5,
        days: 40,
        tier: 'pro',
        note: 'Thank you!',
      );
    }
  });

  testWidgets('Today top E: visit days', (tester) async {
    final now = DateTime.now();
    final day = DateTime.utc(now.year, now.month, now.day);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final n in [1, 128, 10000]) {
        // A run of n days needs only its last week for the sign.
        final streak = computeVisitStreak([
          for (var i = 0; i < 7; i++) day.subtract(Duration(days: i)),
        ], day);
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: Scaffold(
              body: SafeArea(
                child: TodayTop(
                  left: 2,
                  total: 5,
                  greeting: VisitGreeting(
                    streak: VisitStreak(
                      current: n,
                      best: n,
                      today: streak.today,
                      lastVisit: streak.lastVisit,
                      previousVisit: streak.previousVisit,
                      last7Days: streak.last7Days,
                    ),
                    first: false,
                    offline: false,
                    counted: true,
                  ),
                  friends: null,
                  onOpenDay: (_) {},
                  onOpenVisit: () {},
                  inbox: false,
                ),
              ),
            ),
          ),
        );
        await wait(tester, 1200);
        await snap('days$n-${mode.name}');
      }
    }
  });
}
