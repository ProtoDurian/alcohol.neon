// The store billing screens, one screenshot per mockup screen, on a real
// phone or simulator. Each integration_test/billing_screens_<n>_test.dart
// runs every screen but keeps only the shots of its own mockup sections:
// the driver fetches all shots at the end in one reply, and 50 of them run
// the Android emulator out of memory. A fake zinc and a fake store stand in for the network,
// RevenueCat, Apple and Google: no account. Compare the shots with the
// approved mockups (store billing screens). Screens 3.1 and 3.2 are the
// stores' own sheets and only show in a sandbox purchase.
//
// Android: scripts/e2e/run-android.sh integration_test/billing_screens_1_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/billing_screens_1_test.dart --flavor pichu
import 'dart:convert';
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/data/protection_repository.dart';
import 'package:alcohol_neon/data/subscription_repository.dart';
import 'package:alcohol_neon/features/subscription/billing_notices.dart';
import 'package:alcohol_neon/features/subscription/billing_pages.dart';
import 'package:alcohol_neon/features/subscription/billing_widgets.dart';
import 'package:alcohol_neon/features/subscription/change_plan_view.dart';
import 'package:alcohol_neon/features/subscription/delete_warning.dart';
import 'package:alcohol_neon/features/subscription/keep_habits_view.dart';
import 'package:alcohol_neon/features/subscription/plan_picker_view.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/features/subscription/subscription_view.dart';
import 'package:alcohol_neon/features/subscription/upgrade_sheet.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:alcohol_neon/services/store_billing.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/glass_modal.dart';
import 'package:alcohol_neon/widgets/glass_page.dart';
import 'package:alcohol_neon/widgets/paper_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'qa.dart' show initQaBinding;

const _plans = [
  {
    'key': 'free',
    'priceCents': 0,
    'currency': 'USD',
    'habitsMax': 5,
    'habitsUnlimited': false,
    'skipsMonthly': 3,
    'vacationWindowsYearly': 0,
    'vacationMaxDays': 0,
    'freezeBase': 0,
    'freezePolicy': 'starter-weekly-v1',
    'features': ['stake.money'],
  },
  {
    'key': 'pro',
    'priceCents': 499,
    'currency': 'USD',
    'habitsMax': 15,
    'habitsUnlimited': false,
    'skipsMonthly': 5,
    'vacationWindowsYearly': 2,
    'vacationMaxDays': 14,
    'freezeBase': 3,
    'freezePolicy': 'starter-weekly-v1',
    'features': ['proof.strava'],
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
    'vacationMaxDays': 30,
    'freezeBase': 5,
    'freezePolicy': 'starter-weekly-v1',
    'features': ['proof.strava'],
    'storeProductId': 'ultimate_monthly',
    'storeBasePlanId': 'monthly',
  },
];

const _free = {'tier': 'free', 'cancelAtPeriodEnd': false, 'state': 'none'};

Map<String, Object?> _paid(
  String source, {
  String tier = 'pro',
  String state = 'active',
  bool autoRenew = true,
  Map<String, Object?> more = const {},
}) {
  final access = state == 'active' || state == 'grace';
  return {
    'tier': access ? tier : 'free',
    'planTier': tier,
    'cancelAtPeriodEnd': !autoRenew,
    'source': source,
    'state': state,
    'hasAccess': access,
    'autoRenew': access && autoRenew,
    'renewsAt': access && autoRenew && state == 'active'
        ? '2027-01-22T00:00:00Z'
        : null,
    'accessEndsAt': access && !autoRenew ? '2027-01-22T00:00:00Z' : null,
    'checkedAt': '2026-12-22T08:12:00Z',
    ...more,
  };
}

const _habits = [
  ('Morning run', 41),
  ('Read 10 pages', 12),
  ('Gym', 0),
  ('Drink water', 63),
  ('Journal', 5),
  ('Meditate', 28),
  ('Sleep by 11', 90),
  ('Evening walk', 3),
];

Map<String, Object?> _preview(int max, {int count = 8, String tier = 'free'}) =>
    {
      'tier': tier,
      'habitsMax': max,
      'habits': [
        for (var i = 0; i < count; i++)
          {
            'habitId': '00000000-0000-0000-0000-0000000000${10 + i}',
            'task': _habits[i % _habits.length].$1,
            'keep': i < max,
            'currentStreak': _habits[i % _habits.length].$2,
          },
      ],
    };

class _Storefront implements StorefrontService {
  final String? country;
  _Storefront(this.country);
  @override
  Future<StorefrontInfo> resolve() async => StorefrontInfo(
    platform: Platform.isIOS ? 'ios' : 'android',
    countryCode: country,
  );
}

/// The store as far as the screens see it: example Singapore prices.
class _Store implements StoreBilling {
  bool ultimatePrice = true;
  StoreOutcome restoreOutcome = StoreOutcome.purchased;

  @override
  String get company => Platform.isIOS ? 'Apple' : 'Google Play';
  @override
  Future<bool> signIn(String userId) async => true;
  @override
  String? get lastError => null;
  @override
  Future<Map<String, StorePrice>> prices(
    List<({String productId, String? basePlanId})> products,
  ) async => {
    'pro_monthly': const StorePrice(
      productId: 'pro_monthly',
      text: r'S$6.98',
      amount: 6.98,
      currency: 'SGD',
    ),
    if (ultimatePrice)
      'ultimate_monthly': const StorePrice(
        productId: 'ultimate_monthly',
        text: r'S$10.98',
        amount: 10.98,
        currency: 'SGD',
      ),
  };
  @override
  Future<StoreResult> sync() async => const StoreResult(StoreOutcome.purchased);
  @override
  Future<StoreResult> buy(
    String productId, {
    String? basePlanId,
    String? replacing,
    bool deferred = false,
  }) async => const StoreResult(StoreOutcome.cancelled);
  @override
  Future<StoreResult> restore() async => StoreResult(restoreOutcome);
  @override
  Future<Uri> manageUrl() async =>
      Uri.parse('https://apps.apple.com/account/subscriptions');
}

Future<SubscriptionController> _controller({
  List<String> actions = const ['checkout_store', 'restore'],
  String variant = 'store',
  Map<String, Object?> status = _free,
  Map<String, Object?>? preview,
  String? country = 'SG',
  bool offline = false,
  bool launches = true,
  _Store? store,
}) async {
  final api = ApiClient(
    baseUrl: Uri.parse('https://zinc.test'),
    tokenProvider: () async => 'token',
    client: MockClient((req) async {
      final path = req.url.path;
      if (offline && !path.endsWith('/plans')) {
        throw http.ClientException('offline');
      }
      final Object body = path.endsWith('/plans')
          ? _plans
          : path.endsWith('/cta')
          ? {
              'variant': variant,
              'tier': status['tier'],
              'allowedActions': actions,
            }
          : path.endsWith('/downgrade-preview')
          ? preview ?? _preview(5, count: 3)
          : path.endsWith('/keep-habits')
          ? {'habitIds': []}
          : path.contains('/Protection/')
          ? {'balance': 5, 'cap': 5, 'userId': 'user-1'}
          : status;
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
  final c = SubscriptionController(
    repository: SubscriptionRepository(api),
    protections: ProtectionRepository(api),
    storefront: _Storefront(country),
    store: store ?? _Store(),
    userId: 'user-1',
    launcher: (_) async => launches,
  );
  await c.load();
  return c;
}

/// Signed in as Mei, so the picker shows "LazyTax account: mei@example.com".
class _MeiAuth extends ChangeNotifier implements AuthService {
  @override
  Future<UserClaims?> claims() async =>
      const UserClaims(sub: 'user-1', email: 'mei@example.com');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _auth = _MeiAuth();

/// Runs every billing screen and screenshots those in mockup [sections].
void runBillingScreens(Set<int> sections) {
  final binding = initQaBinding();
  final ios = Platform.isIOS;

  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  var converted = false;
  Future<void> shot(WidgetTester tester, String name) async {
    if (!sections.contains(int.parse(name.split('.').first))) return;
    if (!converted && !ios) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
    }
    await wait(tester, 900);
    await binding.takeScreenshot('billing-$name');
  }

  Future<void> show(
    WidgetTester tester,
    Widget home, {
    ThemeMode mode = ThemeMode.light,
  }) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthService>.value(
        value: _auth,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: home,
        ),
      ),
    );
    await wait(tester);
  }

  /// A plain page standing in for Today, with [sheet] opened over it.
  Future<void> sheetOver(
    WidgetTester tester,
    Widget Function(BuildContext) sheet,
  ) async {
    await show(
      tester,
      GlassPage(
        title: 'Today',
        tab: true,
        children: [
          for (final (name, _) in _habits.take(6)) ListTile(title: Text(name)),
        ],
      ),
    );
    final ctx = tester.element(find.text('Today').first);
    showGlassSheet<void>(ctx, sheet);
    await wait(tester, 900);
  }

  testWidgets('store billing screens', (tester) async {
    final store = await _controller();
    final top = await _controller(
      actions: const ['manage_store', 'restore'],
      variant: 'manage',
      status: _paid('apple', tier: 'ultimate'),
    );

    // 1 Limits
    final limits = [
      (
        '1.1-habits',
        PlanLimit.habits,
        'You have 5 habits',
        'That is the most on Free.',
        'Your new habit is saved. Come back to it any time.',
        store,
      ),
      (
        '1.2-skips',
        PlanLimit.skips,
        'No skips left this month',
        'You used all 3. They come back on 1 January.',
        null,
        store,
      ),
      (
        '1.3-vacations',
        PlanLimit.vacations,
        'Vacations need a paid plan',
        'A vacation pauses every habit while you are away.',
        null,
        store,
      ),
      (
        '1.4-strava',
        PlanLimit.strava,
        'Strava proof needs a paid plan',
        'Strava can tick off your runs and rides for you.',
        null,
        store,
      ),
      (
        '1.5-top-plan',
        PlanLimit.skips,
        'No skips left this month',
        'You used all 10. They come back on 1 January.',
        null,
        top,
      ),
    ];
    for (final (name, limit, title, message, note, c) in limits) {
      await sheetOver(
        tester,
        (_) => UpgradeSheet(
          limit: limit,
          title: title,
          message: message,
          note: note,
          controller: c,
        ),
      );
      await shot(tester, name);
    }

    // 2 Plans
    await show(tester, PlanPickerView(controller: store, why: 'habits'));
    await shot(tester, '2.1-picker-store');
    final web = await _controller(
      actions: const ['checkout_web', 'restore'],
      variant: 'web',
      country: 'US',
    );
    await show(tester, PlanPickerView(controller: web));
    await shot(tester, '2.3-picker-web');
    await show(
      tester,
      const BillingMessagePage(
        wisp: WispPose.search,
        busy: true,
        title: 'Checking your plan…',
        body: 'This only takes a moment.',
      ),
    );
    await shot(tester, '2.4-checking');
    await show(tester, const SubscriptionView());
    await shot(tester, '2.5-signed-out');
    final missing = await _controller(store: _Store()..ultimatePrice = false);
    await show(
      tester,
      PlanPickerView(controller: missing, selected: 'ultimate'),
    );
    await shot(tester, '2.6-price-missing');
    final pro = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(ios ? 'apple' : 'google'),
    );
    await show(
      tester,
      SubscriptionView(controller: await _controller(offline: true)),
    );
    await shot(tester, '2.7-offline');

    // 3 Pay
    await show(
      tester,
      StatusCheckPage(
        controller: web,
        wisp: WispPose.sit,
        title: 'Finish in your browser',
        body: 'Come back here when you are done. We will check for you.',
        secondLabel: 'Open the page again',
        secondAccent: true,
        onSecond: () {},
      ),
    );
    await shot(tester, '3.3-web');
    await show(tester, CheckingPurchasePage(controller: store));
    await shot(tester, '3.4-checking-purchase');
    await show(tester, SuccessPage(controller: pro, tier: 'pro'));
    await shot(tester, '3.5-success');
    await show(
      tester,
      PlanPickerView(controller: store, banner: PickerBanner.cancelled),
    );
    await shot(tester, '3.6-cancelled');
    await show(
      tester,
      StatusCheckPage(
        controller: store,
        wisp: WispPose.nap,
        title: ios ? 'Waiting for approval' : 'Payment pending',
        body: ios
            ? 'A parent needs to say yes in Ask to Buy. You keep Free until '
                  'then.'
            : 'Follow the steps in Google Play to finish. You keep Free '
                  'until then.',
        secondLabel: 'Done',
      ),
    );
    await shot(tester, ios ? '3.7-ask-to-buy' : '3.9-google-pending');
    final noAnswer = await _controller(
      status: {
        ..._free,
        'pending': {
          'attemptId': '00000000-0000-0000-0000-000000000001',
          'tier': 'pro',
          'source': 'apple',
          'until': '2026-12-21T00:00:00Z',
          'expired': true,
        },
      },
    );
    await show(tester, PlanPickerView(controller: noAnswer));
    await shot(tester, '3.8-no-answer');
    await show(
      tester,
      BillingMessagePage(
        wisp: WispPose.puzzled,
        title: 'Payment failed',
        body:
            'Your plan hasn’t changed. Check your payment method, then try '
            'again.',
        actions: [
          PaperButton(label: 'Try again', onPressed: () {}),
          BillingTextButton('Not now', onPressed: () {}),
        ],
      ),
    );
    await shot(tester, '3.10-failed');
    await show(
      tester,
      StatusCheckPage(
        controller: store,
        wisp: WispPose.search,
        title: 'Don’t pay again',
        body: 'We’re still checking your payment. You may have paid already.',
        secondLabel: 'Get help',
        secondAccent: true,
        onSecond: () {},
      ),
    );
    await shot(tester, '3.11-unsure');
    await show(
      tester,
      PlanPickerView(controller: store, banner: PickerBanner.priceChanged),
    );
    await shot(tester, '3.12-price-changed');
    final conflict = await _controller(
      actions: const ['manage_store', 'restore'],
      variant: 'manage',
      status: _paid('apple', more: {'supportRequired': true}),
    );
    await show(tester, SubscriptionView(controller: conflict));
    await shot(tester, '3.13-two-payments');

    // 4 Manage
    await show(tester, SubscriptionView(controller: pro));
    await shot(tester, ios ? '4.1-apple' : '4.2-google');
    final webUs = await _controller(
      actions: const ['manage_web', 'restore'],
      variant: 'manage',
      status: _paid('web'),
      country: 'US',
    );
    await show(tester, SubscriptionView(controller: webUs));
    await shot(tester, '4.3-web-us');
    final webNoLink = await _controller(
      actions: const ['cancel_in_app', 'restore'],
      variant: 'manage',
      status: _paid('web'),
    );
    await show(tester, SubscriptionView(controller: webNoLink));
    await shot(tester, '4.4-web-no-link');
    final noOpen = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(ios ? 'apple' : 'google'),
      launches: false,
    );
    await noOpen.manageStore();
    await show(tester, SubscriptionView(controller: noOpen));
    await shot(tester, '4.5-store-wont-open');

    // 5 Change
    await show(
      tester,
      ChangePlanView(
        controller: pro,
        from: pro.planFor('pro')!,
        to: pro.planFor('ultimate')!,
      ),
    );
    await shot(tester, '5.1-up');
    final ult = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(ios ? 'apple' : 'google', tier: 'ultimate'),
      preview: _preview(15, count: 18, tier: 'pro'),
    );
    await show(
      tester,
      ChangePlanView(
        controller: ult,
        from: ult.planFor('ultimate')!,
        to: ult.planFor('pro')!,
      ),
    );
    await shot(tester, '5.2-down');
    final booked = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(
        ios ? 'apple' : 'google',
        tier: 'ultimate',
        more: {'nextTier': 'pro', 'accessEndsAt': '2027-01-22T00:00:00Z'},
      ),
      preview: _preview(15, count: 18, tier: 'pro'),
    );
    await show(tester, SubscriptionView(controller: booked));
    await shot(tester, '5.3-booked');

    // 6 Cancel
    final cancelled = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(ios ? 'apple' : 'google', autoRenew: false),
      preview: _preview(5),
    );
    await show(tester, SubscriptionView(controller: cancelled));
    await shot(tester, '6.1-cancelled');
    await show(tester, SubscriptionView(controller: webNoLink));
    await tester.tap(find.text('Cancel subscription'));
    await wait(tester, 900);
    await shot(tester, ios ? '6.2-stop-renewal' : '6.3-stop-renewal');

    // 7 Habits
    await show(
      tester,
      Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showKeepHabitsNotice(ctx, cancelled),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await wait(tester, 900);
    await shot(tester, '7.1-notice');
    await show(tester, KeepHabitsView(controller: cancelled));
    await shot(tester, '7.2-pick');
    await show(
      tester,
      BillingMessagePage(
        wisp: WispPose.cheer,
        happy: true,
        title: 'Choices saved',
        body: 'You can change them until 22 January.',
        actions: [PaperButton(label: 'Done', onPressed: () {})],
      ),
    );
    await shot(tester, '7.3-saved');

    // 8 Problems
    final grace = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(
        ios ? 'apple' : 'google',
        state: 'grace',
        more: {
          'accessEndsAt': '2026-12-29T00:00:00Z',
          'graceEndsAt': '2026-12-29T00:00:00Z',
        },
      ),
    );
    await show(
      tester,
      GlassPage(
        title: 'Today',
        tab: true,
        children: [
          BillingNotices(controller: grace),
          for (final (name, _) in _habits.take(5)) ListTile(title: Text(name)),
        ],
      ),
    );
    await shot(tester, '8.1-today');
    await show(tester, SubscriptionView(controller: grace));
    await shot(tester, '8.2-grace');
    final webGrace = await _controller(
      actions: const ['cancel_in_app', 'restore'],
      variant: 'manage',
      status: _paid(
        'web',
        state: 'grace',
        more: {'accessEndsAt': '2026-12-29T00:00:00Z'},
      ),
    );
    await show(tester, SubscriptionView(controller: webGrace));
    await shot(tester, '8.3-web-grace');
    final retrying = await _controller(
      actions: const ['manage_store', 'restore'],
      variant: 'manage',
      status: _paid(ios ? 'apple' : 'google', state: 'retrying'),
    );
    await show(tester, SubscriptionView(controller: retrying));
    await shot(tester, '8.4-retrying');
    final fixed = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(ios ? 'apple' : 'google'),
    );
    await show(tester, SubscriptionView(controller: fixed));
    await shot(tester, '8.5-fixed');
    final ended = await _controller(
      status: _paid(
        ios ? 'apple' : 'google',
        state: 'ended',
        more: {'endedAt': '2027-01-22T00:00:00Z', 'endReason': 'expired'},
      ),
    );
    await show(tester, SubscriptionView(controller: ended));
    await shot(tester, '8.6-ended');
    final refund = await _controller(
      status: _paid(
        ios ? 'apple' : 'google',
        state: 'ended',
        more: {'endedAt': '2026-12-20T00:00:00Z', 'endReason': 'refunded'},
      ),
    );
    await show(tester, SubscriptionView(controller: refund));
    await shot(tester, '8.7-refund');
    if (!ios) {
      final pauseBooked = await _controller(
        actions: const ['manage_store', 'change_plan', 'restore'],
        variant: 'manage',
        status: _paid(
          'google',
          more: {
            'pauseAt': '2027-01-22T00:00:00Z',
            'accessEndsAt': '2027-01-22T00:00:00Z',
          },
        ),
      );
      await show(tester, SubscriptionView(controller: pauseBooked));
      await shot(tester, '8.8-pause-booked');
      final paused = await _controller(
        status: _paid(
          'google',
          state: 'paused',
          more: {'resumeAt': '2027-02-22T00:00:00Z'},
        ),
      );
      await show(tester, SubscriptionView(controller: paused));
      await shot(tester, '8.9-paused');
    }

    // 9 Restore
    await show(
      tester,
      const BillingMessagePage(
        wisp: WispPose.search,
        back: false,
        busy: true,
        title: 'Checking past purchases…',
        body: 'You won’t be charged.',
      ),
    );
    await shot(tester, '9.1-checking');
    await show(tester, RestorePage(controller: fixed));
    await shot(tester, '9.2-found');
    await show(tester, RestorePage(controller: store));
    await shot(tester, '9.3-nothing');
    final other = await _controller(
      store: _Store()..restoreOutcome = StoreOutcome.otherAccount,
    );
    await show(tester, RestorePage(controller: other));
    await shot(tester, '9.4-other-account');
    await show(tester, RestorePage(controller: conflict));
    await shot(tester, '9.5-no-owner');
    final broken = await _controller(
      store: _Store()..restoreOutcome = StoreOutcome.unsure,
    );
    await show(tester, RestorePage(controller: broken));
    await shot(tester, '9.6-check-failed');

    // 10 Delete
    await show(tester, DeleteWarningView(controller: fixed));
    await shot(tester, '10.1-store-renews');
    await show(tester, DeleteWarningView(controller: cancelled));
    await shot(tester, '10.2-renewal-off');

    // 11 The approved subscription looks, in both themes.
    final pay = ios ? 'apple' : 'google';
    final proStore = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(pay),
    );
    final ultStore = await _controller(
      actions: const ['manage_store', 'change_plan', 'restore'],
      variant: 'manage',
      status: _paid(pay, tier: 'ultimate'),
      preview: _preview(15, count: 18, tier: 'pro'),
    );
    final looks = <(String, Widget)>[
      ('free', SubscriptionView(controller: store)),
      ('pro', SubscriptionView(controller: proStore)),
      ('ultimate', SubscriptionView(controller: ultStore)),
      ('web', SubscriptionView(controller: webNoLink)),
      ('pick-pro', PlanPickerView(controller: store)),
      (
        'pick-ultimate',
        PlanPickerView(controller: store, selected: 'ultimate'),
      ),
      (
        'change-up',
        ChangePlanView(
          controller: proStore,
          from: proStore.planFor('pro')!,
          to: proStore.planFor('ultimate')!,
        ),
      ),
      (
        'change-down',
        ChangePlanView(
          controller: ultStore,
          from: ultStore.planFor('ultimate')!,
          to: ultStore.planFor('pro')!,
        ),
      ),
      ('web-plans', WebPlansView(controller: webNoLink)),
      ('cancelled', SubscriptionView(controller: cancelled)),
    ];
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final (i, (name, page)) in looks.indexed) {
        await show(tester, page, mode: mode);
        await wait(tester, 1500); // Wisp loads
        await shot(tester, '11.${i + 1}-$name-${mode.name}');
      }
    }
  });
}
