import 'dart:convert';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/date_format.dart';
import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/data/subscription_repository.dart';
import 'package:alcohol_neon/features/charity/charity_picker.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_controller.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/payment/consent_service.dart';
import 'package:alcohol_neon/features/payment/payment_consent_collector.dart';
import 'package:alcohol_neon/features/settings/settings_view.dart';
import 'package:alcohol_neon/features/settings/timezone_picker.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/features/subscription/subscription_view.dart';
import 'package:alcohol_neon/widgets/paper_button.dart';
import 'package:alcohol_neon/features/vacation/vacation_controller.dart';
import 'package:alcohol_neon/features/vacation/vacation_create_view.dart';
import 'package:alcohol_neon/features/vacation/vacation_list_view.dart';
import 'package:alcohol_neon/generated/zinc/models/charity_principal_res.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:alcohol_neon/services/widget_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:alcohol_neon/widgets/glass_list.dart';
import 'package:alcohol_neon/widgets/glass_modal.dart';
import 'package:alcohol_neon/widgets/glass_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

const platforms = [TargetPlatform.iOS, TargetPlatform.android];

/// Pumps a home page with an Open button that pushes [page], so the page can
/// pop a result. Returns what it popped through [result].
Future<void> pumpPushed(
  WidgetTester tester,
  WidgetBuilder page, {
  required TargetPlatform platform,
  SessionHarness? harness,
  void Function(Object?)? result,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final app = MaterialApp(
    theme: AppTheme.light.copyWith(platform: platform),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              final r = await Navigator.of(
                context,
              ).push<Object?>(MaterialPageRoute(builder: page));
              result?.call(r);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpWidget(
    harness == null
        ? app
        : MultiProvider(
            providers: [
              ChangeNotifierProvider<SessionController>.value(
                value: harness.session,
              ),
              ChangeNotifierProvider<AuthService>.value(value: harness.auth),
            ],
            child: app,
          ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Future<void> tearDownHarness(WidgetTester tester, SessionHarness h) async {
  await tester.pumpWidget(const SizedBox.shrink());
  h.dispose();
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

Map<String, Object?> _vacation(String id, int fromDays, int toDays) => {
  'id': id,
  'startDate': formatStandardDate(_today().add(Duration(days: fromDays))),
  'endDate': formatStandardDate(_today().add(Duration(days: toDays))),
  'timezone': 'Asia/Singapore',
};

Iterable<http.Request> _calls(SessionHarness h, String method, String path) =>
    h.requests.where((r) => r.method == method && r.url.path.endsWith(path));

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const timezoneChannel = MethodChannel('flutter_timezone');

  setUpAll(loadHarnessConfig);
  setUp(() {
    messenger.setMockMethodCallHandler(timezoneChannel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(timezoneChannel, null));

  group('Vacations', () {
    // One on now, one coming up, one long past.
    Future<http.Response?> vacations(http.Request r) async {
      if (r.method == 'GET' && r.url.path.endsWith('/Vacation/user-1')) {
        return jsonResponse([
          _vacation('v1', -2, 3),
          _vacation('v2', 30, 34),
          _vacation('v3', -60, -56),
        ]);
      }
      if (r.method == 'DELETE') return http.Response('', 204);
      return null;
    }

    for (final platform in platforms) {
      final ios = platform == TargetPlatform.iOS;

      testWidgets(
        '${platform.name}: the active vacation leads, past ones '
        'fold away, and scheduling is a ${ios ? 'bar +' : 'floating paper button'}',
        (tester) async {
          final h = SessionHarness(respond: vacations);
          await h.start();
          await pumpPushed(
            tester,
            (_) => const VacationListView(),
            platform: platform,
            harness: h,
          );

          expect(find.text('On vacation now'), findsOneWidget);
          expect(find.text('4 days left'), findsOneWidget);
          expect(find.text('End today'), findsOneWidget);
          expect(find.text('Coming up'), findsOneWidget);
          // Past vacations stay folded until asked for.
          expect(find.text('1 past vacation'), findsOneWidget);
          expect(find.text('3 – 7 Aug'), findsNothing);
          await tester.tap(find.text('1 past vacation'));
          await tester.pumpAndSettle();
          expect(find.text('1 past vacation'), findsNothing);
          expect(find.text('Hide'), findsOneWidget);

          expect(
            find.widgetWithIcon(GlassIconButton, Icons.add_rounded),
            ios ? findsOneWidget : findsNothing,
          );
          expect(
            find.widgetWithText(PaperButton, 'Schedule vacation'),
            ios ? findsNothing : findsOneWidget,
          );
          await tearDownHarness(tester, h);
        },
      );

      testWidgets('${platform.name}: swiping an upcoming vacation asks, then '
          'deletes it', (tester) async {
        final h = SessionHarness(respond: vacations);
        await h.start();
        await pumpPushed(
          tester,
          (_) => const VacationListView(),
          platform: platform,
          harness: h,
        );

        await tester.drag(
          find.byKey(const ValueKey('vacation-v2')),
          const Offset(-600, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('Delete this vacation?'), findsOneWidget);
        expect(_calls(h, 'DELETE', '/v2'), isEmpty);
        await tester.tap(
          ios
              ? find.widgetWithText(CupertinoActionSheetAction, 'Delete')
              : find.widgetWithText(TextButton, 'Delete'),
        );
        await tester.pumpAndSettle();
        expect(_calls(h, 'DELETE', '/Vacation/user-1/v2'), hasLength(1));
        await tearDownHarness(tester, h);
      });
    }

    for (final landed in [true, false]) {
      testWidgets('End today gets a 500: the reload decides '
          '(${landed ? 'it ended, no error' : 'still on, error'})', (
        tester,
      ) async {
        var ended = false;
        final h = SessionHarness(
          respond: (r) async {
            if (r.method == 'PATCH' && r.url.path.endsWith('/end-today')) {
              ended = landed;
              return http.Response('', 500);
            }
            if (r.method == 'GET' && r.url.path.endsWith('/Vacation/user-1')) {
              return jsonResponse([_vacation('v1', -2, ended ? 0 : 3)]);
            }
            return null;
          },
        );
        await h.start();
        final controller = VacationController(h.session);
        await controller.load();
        expect(controller.items.single.isActive, isTrue);

        await controller.endToday('v1');
        expect(_calls(h, 'PATCH', '/v1/end-today'), hasLength(1));
        if (landed) {
          expect(controller.actionError, isNull);
        } else {
          expect(controller.actionError?.status, 500);
          expect(controller.actionDoing, 'end the vacation');
        }
        controller.dispose();
        h.dispose();
      });
    }

    testWidgets('android: pressing and holding a vacation also deletes it', (
      tester,
    ) async {
      final h = SessionHarness(respond: vacations);
      await h.start();
      await pumpPushed(
        tester,
        (_) => const VacationListView(),
        platform: TargetPlatform.android,
        harness: h,
      );
      await tester.longPress(find.byKey(const ValueKey('vacation-v2')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(_calls(h, 'DELETE', '/Vacation/user-1/v2'), hasLength(1));
      await tearDownHarness(tester, h);
    });

    for (final platform in platforms) {
      testWidgets('${platform.name}: scheduling picks the first and last day '
          'on the page calendar', (tester) async {
        final h = SessionHarness(
          respond: (r) async {
            if (r.url.path.endsWith('/Vacation/user-1')) {
              return r.method == 'POST'
                  ? jsonResponse({'id': 'v9', ...jsonDecode(r.body) as Map})
                  : jsonResponse(<Object>[]);
            }
            return null;
          },
        );
        await h.start();
        final controller = VacationController(h.session);
        Object? popped;
        await pumpPushed(
          tester,
          (_) => ChangeNotifierProvider.value(
            value: controller,
            child: const VacationCreateView(),
          ),
          platform: platform,
          harness: h,
          result: (r) => popped = r,
        );

        final button = find.widgetWithText(GlassButton, 'Schedule vacation');
        expect(tester.widget<GlassButton>(button).onPressed, isNull);

        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('10'));
        await tester.pumpAndSettle();
        expect(find.text('Now tap the last day.'), findsOneWidget);
        await tester.tap(find.text('12'));
        await tester.pumpAndSettle();
        expect(find.text('3 days'), findsOneWidget);

        await tester.tap(button);
        await tester.pumpAndSettle();
        final next = DateTime(_today().year, _today().month + 1);
        final body =
            jsonDecode(_calls(h, 'POST', '/Vacation/user-1').single.body)
                as Map;
        expect(body['startDate'], formatStandardDate(next.copyWith(day: 10)));
        expect(body['endDate'], formatStandardDate(next.copyWith(day: 12)));
        expect(popped, true);
        controller.dispose();
        await tearDownHarness(tester, h);
      });
    }
  });

  group('Subscription', () {
    final plans = [
      {
        'key': 'pro',
        'priceCents': 500,
        'habitsUnlimited': true,
        'skipsMonthly': 5,
        'vacationWindowsYearly': 4,
        'freezeBase': 1,
      },
      {
        'key': 'free',
        'priceCents': 0,
        'habitsMax': 3,
        'habitsUnlimited': false,
        'skipsMonthly': 2,
        'vacationWindowsYearly': 1,
        'freezeBase': 0,
      },
    ];

    Future<void> pump(
      WidgetTester tester,
      String variant, {
      List<Map<String, Object?>>? planList,
      String tier = 'free',
    }) async {
      final c = SubscriptionController(
        repository: SubscriptionRepository(
          ApiClient(
            baseUrl: Uri.parse('https://zinc.test'),
            tokenProvider: () async => 'token',
            client: MockClient(
              (req) async => http.Response(
                jsonEncode(
                  req.url.path.endsWith('/plans')
                      ? planList ?? plans
                      : req.url.path.endsWith('/Subscription/user-1')
                      ? {'tier': tier, 'cancelAtPeriodEnd': false}
                      : {'variant': variant, 'tier': tier},
                ),
                200,
                headers: {'content-type': 'application/json'},
              ),
            ),
          ),
        ),
        storefront: _Storefront(),
        userId: 'user-1',
        launcher: (_) async => true,
      );
      addTearDown(c.dispose);
      await c.load();
      await tester.pumpWidget(
        MaterialApp(home: SubscriptionView(controller: c)),
      );
      await tester.pump();
    }

    testWidgets('lists what the plan includes, and See plans where the app '
        'may sell', (tester) async {
      await pump(tester, 'subscribe');
      expect(find.text("You're on Free"), findsOneWidget);
      expect(find.text('Up to 3 habits'), findsOneWidget);
      expect(find.text('2 skips each month'), findsOneWidget);
      expect(find.text('1 vacation a year'), findsOneWidget);
      expect(find.widgetWithText(PaperButton, 'See plans'), findsOneWidget);
    });

    testWidgets('a restricted storefront shows only its own plan', (
      tester,
    ) async {
      await pump(tester, 'neutral');
      expect(find.text("You're on Free"), findsOneWidget);
      expect(find.text('Up to 3 habits'), findsOneWidget);
      expect(find.text('Unlimited habits'), findsNothing);
      expect(find.byType(PaperButton), findsNothing);
    });

    List<Map<String, Object?>> freezePlans(String? policy) => [
      for (final (key, price, base) in [
        ('free', 0, 0),
        // Asymmetric numbers: nothing may come from hard-coded 3 and 5.
        ('pro', 499, 4),
        ('ultimate', 999, 9),
      ])
        {
          'key': key,
          'priceCents': price,
          'habitsMax': 3,
          'habitsUnlimited': false,
          'skipsMonthly': 3,
          'vacationWindowsYearly': 0,
          'freezeBase': base,
          'freezePolicy': policy,
        },
    ];

    testWidgets('PlanPerks_UseServerCapAndOnceOnlyQualification', (
      tester,
    ) async {
      await pump(
        tester,
        'manage',
        planList: freezePlans('starter-weekly-v1'),
        tier: 'pro',
      );
      expect(find.text('Up to 4 freezes'), findsOneWidget);
      expect(
        find.text('P.S. Do every habit for a week. Get 1 freeze!'),
        findsOneWidget,
      );
    });

    testWidgets('an unknown freeze policy states only the cap', (tester) async {
      await pump(
        tester,
        'manage',
        planList: freezePlans('later-v9'),
        tier: 'pro',
      );
      expect(find.text('Up to 4 freezes'), findsOneWidget);
      expect(find.textContaining('Get 1 freeze'), findsNothing);
    });

    testWidgets('neutral Free: no freeze line, purchase button or next plan', (
      tester,
    ) async {
      await pump(tester, 'neutral', planList: freezePlans('starter-weekly-v1'));
      expect(find.textContaining('freeze'), findsNothing);
      expect(find.byType(PaperButton), findsNothing);
    });
  });

  group('Charity picker', () {
    Future<http.Response?> charities(http.Request r) async {
      final path = r.url.path;
      if (path.endsWith('/Charity/supported-countries')) {
        return jsonResponse(['SG', 'US']);
      }
      if (path.endsWith('/Charity')) {
        return jsonResponse([
          {
            'id': 'ch1',
            'name': 'Red Cross',
            'countries': ['SG'],
          },
          {
            'id': 'ch2',
            'name': 'Furkids',
            'countries': ['SG'],
          },
        ]);
      }
      if (path.endsWith('/Charity/ch2')) {
        return jsonResponse({
          'principal': {
            'id': 'ch2',
            'name': 'Furkids',
            'mission': 'Rescues and rehomes cats in Singapore.',
          },
        });
      }
      return null;
    }

    for (final platform in platforms) {
      testWidgets('${platform.name}: marks the current charity, and its info '
          'button lets you read one before choosing it', (tester) async {
        final h = SessionHarness(respond: charities);
        await h.start();
        Object? picked;
        await pumpPushed(
          tester,
          (_) => CharityPicker(
            repository: h.session.charities,
            causeRepository: h.session.causes,
            selectedId: 'ch1',
          ),
          platform: platform,
          harness: h,
          result: (r) => picked = r,
        );

        expect(find.text('Selected · Singapore'), findsOneWidget);
        await tester.tap(find.byTooltip('About Furkids'));
        await tester.pumpAndSettle();
        expect(
          find.text('Rescues and rehomes cats in Singapore.'),
          findsOneWidget,
        );
        await tester.tap(
          find.widgetWithText(GlassButton, 'Choose this charity'),
        );
        await tester.pumpAndSettle();
        expect((picked as CharityPrincipalRes?)?.id, 'ch2');
        await tearDownHarness(tester, h);
      });
    }

    testWidgets('filters open in place, Clear all resets them, and a '
        'failed search keeps them for Retry', (tester) async {
      var fail = false;
      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (path.endsWith('/Causes')) {
            return jsonResponse([
              {'id': 'k1', 'key': '95', 'name': 'Society > Clean Water'},
              {'id': 'k2', 'key': '69', 'name': 'Animals'},
            ]);
          }
          if (path.endsWith('/Charity')) {
            if (fail) return jsonResponse({'title': 'Down'}, 503);
            // 51 back: there are more than 50.
            return jsonResponse([
              for (var i = 0; i < 51; i++)
                {
                  'id': 'c$i',
                  'name': 'Charity ${i.toString().padLeft(2, '0')}',
                  'countries': ['US'],
                },
            ]);
          }
          return charities(r);
        },
      );
      await h.start();
      await pumpPushed(
        tester,
        (_) => CharityPicker(
          repository: h.session.charities,
          causeRepository: h.session.causes,
        ),
        platform: TargetPlatform.android,
        harness: h,
      );
      expect(find.text('Showing 50. Add a name or filter.'), findsOneWidget);
      expect(find.text('Charity 49'), findsOneWidget);
      expect(find.text('Charity 50'), findsNothing);

      await tester.tap(find.text('Country: Any'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Search countries'),
        'unit',
      );
      await tester.pumpAndSettle();
      expect(find.text('Singapore'), findsNothing);
      await tester.tap(find.text('United States').first);
      await tester.pumpAndSettle();
      expect(find.text('Country: United States'), findsOneWidget);

      await tester.tap(find.text('Cause: Any'));
      await tester.pumpAndSettle();
      // The cause's parent sits under its name.
      expect(find.text('Society'), findsOneWidget);
      await tester.tap(find.text('Clean Water'));
      await tester.pumpAndSettle();
      expect(find.text('Cause: Clean Water'), findsOneWidget);
      final query = _calls(h, 'GET', '/Charity').last.url.queryParameters;
      expect(query['Country'], 'US');
      expect(query['CauseKey'], '95');
      expect(query['Limit'], '51');

      fail = true;
      await tester.enterText(
        find.widgetWithText(TextField, 'Search charities'),
        'zzzz',
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(
        find.widgetWithText(ErrorCard, 'Couldn’t load charities'),
        findsOneWidget,
      );
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      final retried = _calls(h, 'GET', '/Charity').last.url.queryParameters;
      expect(retried['Name'], 'zzzz');
      expect(retried['Country'], 'US');

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(find.text('Country: Any'), findsOneWidget);
      expect(find.text('Cause: Any'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'zzzz'), findsNothing);
      final cleared = _calls(h, 'GET', '/Charity').last.url.queryParameters;
      expect(cleared.containsKey('Name'), isFalse);
      expect(cleared.containsKey('Country'), isFalse);
      await tearDownHarness(tester, h);
    });
  });

  testWidgets('the timezone list groups cities by region and searches them', (
    tester,
  ) async {
    Object? picked;
    await pumpPushed(
      tester,
      (_) => const TimezonePicker(
        timezones: [
          'America/Argentina/Buenos_Aires',
          'America/New_York',
          'Asia/Singapore',
          'Asia/Tokyo',
          'UTC',
        ],
        selected: 'Asia/Tokyo',
      ),
      platform: TargetPlatform.iOS,
      result: (r) => picked = r,
    );
    for (final region in ['America', 'Asia', 'Other']) {
      expect(find.text(region), findsOneWidget);
    }
    expect(find.text('Buenos Aires'), findsOneWidget);
    expect(find.text('Argentina'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('Asia/Tokyo')),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'new york');
    await tester.pumpAndSettle();
    expect(find.text('Asia'), findsNothing);
    await tester.tap(find.text('New York'));
    await tester.pumpAndSettle();
    expect(picked, 'America/New_York');
  });

  testWidgets('an open glass sheet repaints when the phone switches to light '
      'mode', (tester) async {
    final mode = ValueNotifier(ThemeMode.dark);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: mode,
        builder: (_, m, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: m,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showGlassSheet<void>(context, (_) => const Text('Sheet')),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // The nearest ancestor that paints a colour behind the sheet's content.
    Color? surface() {
      for (final w in tester.widgetList(
        find.ancestor(
          of: find.text('Sheet'),
          matching: find.byWidgetPredicate((_) => true),
        ),
      )) {
        final color = switch (w) {
          Material(:final color) => color,
          DecoratedBox(decoration: BoxDecoration(:final color)) => color,
          _ => null,
        };
        if (color != null && color.a > 0) return color;
      }
      return null;
    }

    expect(surface(), Paper.skyDark.glass);
    mode.value = ThemeMode.light;
    await tester.pumpAndSettle();
    expect(surface(), Paper.skyLight.glass);
  });

  group('Payment consent', () {
    Future<http.Response?> customer(http.Request r) async {
      if (r.url.path.endsWith('/Payment/user-1/customers')) {
        return jsonResponse({'customerId': 'c1', 'clientSecret': 's1'});
      }
      return null;
    }

    for (final continueOn in [false, true]) {
      testWidgets(
        'the glass sheet explains the card; '
        '${continueOn ? 'Continue opens the card form' : 'Not now cancels'}',
        (tester) async {
          final h = SessionHarness(respond: customer);
          await h.start();
          final collector = _Collector();
          final service = ConsentService(
            h.session,
            collectorFactory: () => collector,
          );
          Result<void>? result;
          await pumpPushed(
            tester,
            (_) => Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async =>
                        result = await service.ensureConsent(context),
                    child: const Text('Stake'),
                  ),
                ),
              ),
            ),
            platform: TargetPlatform.iOS,
            harness: h,
          );
          await tester.tap(find.text('Stake'));
          await tester.pumpAndSettle();

          expect(find.text('Add a card to stake'), findsOneWidget);
          expect(find.text('Charged only when you miss'), findsOneWidget);
          expect(find.text('Kept by Airwallex'), findsOneWidget);
          await tester.tap(
            continueOn
                ? find.widgetWithText(GlassButton, 'Continue')
                : find.text('Not now'),
          );
          await tester.pumpAndSettle();

          expect(collector.calls, continueOn ? 1 : 0);
          // LT-20: nothing is provisioned before Continue (New habit → Money
          // shares this flow).
          expect(_calls(h, 'PUT', '/customers'), hasLength(continueOn ? 1 : 0));
          expect(result, isA<Err<void>>());
          await tearDownHarness(tester, h);
        },
      );
    }

    // The busy row's spinner never stops, so pump a fixed time instead of
    // settling.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    // LT-20: Settings' Payment row. [consents] answers each consent GET in
    // turn (the last repeats); the session's bootstrap read is the first.
    Future<SessionHarness> settings(
      WidgetTester tester,
      List<http.Response Function()> consents, {
      _Collector? collector,
    }) async {
      var reads = 0;
      final h = SessionHarness(
        respond: (r) async {
          if (r.url.path.endsWith('/consent')) {
            if (r.method == 'DELETE') return http.Response('', 204);
            final i = reads < consents.length ? reads : consents.length - 1;
            reads++;
            return consents[i]();
          }
          return customer(r);
        },
      );
      await h.start();
      await pumpPushed(
        tester,
        (_) => SettingsView(collectorFactory: () => collector ?? _Collector()),
        platform: TargetPlatform.iOS,
        harness: h,
      );
      return h;
    }

    http.Response noCard() => jsonResponse({'hasPaymentConsent': false});
    http.Response card() => jsonResponse({
      'hasPaymentConsent': true,
      'consentId': 'pc1',
      'status': 'Verified',
    });
    http.Response down() =>
        jsonResponse({'title': 'Unavailable', 'status': 503}, 503);
    final retry = find.widgetWithText(GlassButton, 'Retry');

    testWidgets('ConsentStatusFailure_ShowsRetryNotEmptyOrVerified', (
      tester,
    ) async {
      final h = await settings(tester, [noCard, down, noCard]);
      expect(find.text('Card status unavailable'), findsOneWidget);
      expect(find.text('No card on file'), findsNothing);
      expect(find.text('Card on file'), findsNothing);
      expect(retry, findsOneWidget);
      await tester.tap(retry);
      await settle(tester);
      expect(find.text('No card on file'), findsOneWidget);
      expect(find.widgetWithText(GlassButton, 'Add card'), findsOneWidget);
      // Opening Settings and Retry only read; nothing is set up.
      expect(_calls(h, 'PUT', '/customers'), isEmpty);
      await tearDownHarness(tester, h);
    });

    testWidgets('AddCard_NotNowDoesNotProvisionCustomer', (tester) async {
      final collector = _Collector();
      final h = await settings(tester, [noCard], collector: collector);
      await tester.tap(find.widgetWithText(GlassButton, 'Add card'));
      await settle(tester);
      expect(find.text('Add a card to stake'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      expect(_calls(h, 'PUT', '/customers'), isEmpty);
      expect(_calls(h, 'GET', '/client-secret'), isEmpty);
      expect(collector.calls, 0);
      // Back to the empty row, quietly.
      expect(find.text('No card on file'), findsOneWidget);
      expect(find.text('Payment setup cancelled'), findsNothing);
      await tearDownHarness(tester, h);
    });

    testWidgets('stakes off: Settings has no card section', (tester) async {
      stakesOff();
      final h = await settings(tester, [noCard]);
      expect(find.text('Timezone'), findsWidgets);
      expect(find.text('Payment'), findsNothing);
      expect(find.text('No card on file'), findsNothing);
      expect(find.text('Add card'), findsNothing);
      await tearDownHarness(tester, h);
    });

    testWidgets('ConsentStatus_IncompleteShowsFinishSetup', (tester) async {
      final h = await settings(tester, [
        () => jsonResponse({
          'hasPaymentConsent': false,
          'consentId': 'pc1',
          'status': 'RequiresPaymentMethod',
        }),
      ]);
      expect(find.text('Card setup incomplete'), findsOneWidget);
      expect(find.text('No card on file'), findsNothing);
      await tester.tap(find.widgetWithText(GlassButton, 'Finish setup'));
      await settle(tester);
      expect(find.text('Add a card to stake'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      await tearDownHarness(tester, h);
    });

    testWidgets('SettingsFalseStatus_ReplacesStaleVerifiedSessionBeforeSetup', (
      tester,
    ) async {
      // The session started with a card; zinc now says there is none.
      final h = await settings(tester, [card, noCard]);
      expect(find.text('No card on file'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Add card'));
      await settle(tester);
      expect(find.text('Add a card to stake'), findsOneWidget);
      expect(find.text('Card added'), findsNothing);
      await tester.tap(find.text('Not now'));
      await settle(tester);
      await tearDownHarness(tester, h);
    });

    testWidgets('RemoveThenRefreshFailure_ShowsUnknownNotVerified', (
      tester,
    ) async {
      final h = await settings(tester, [card, card, down]);
      expect(find.text('Card on file'), findsOneWidget);
      await tester.ensureVisible(find.text('Remove card'));
      await settle(tester);
      await tester.tap(find.text('Remove card'));
      await settle(tester);
      await tester.tap(find.text('Remove card').last);
      await settle(tester);
      expect(find.text('Card status unavailable'), findsOneWidget);
      expect(find.text('Card on file'), findsNothing);
      expect(find.text('No card on file'), findsNothing);
      expect(find.text('Card removed'), findsNothing);
      expect(retry, findsOneWidget);
      await tearDownHarness(tester, h);
    });

    for (final saved in [true, false]) {
      testWidgets(
        'Continue, then ${saved ? 'a confirmed card shows Card on '
                  'file' : 'closing the card form returns to Add card quietly'}',
        (tester) async {
          final collector = _Collector(saved: saved);
          final h = await settings(tester, [
            noCard,
            noCard,
            saved ? card : noCard,
          ], collector: collector);
          await tester.tap(find.widgetWithText(GlassButton, 'Add card'));
          await settle(tester);
          await tester.tap(find.widgetWithText(GlassButton, 'Continue'));
          await settle(tester);
          expect(collector.calls, 1);
          expect(_calls(h, 'PUT', '/customers'), hasLength(1));
          expect(
            find.text('Card on file'),
            saved ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('Card added'),
            saved ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('No card on file'),
            saved ? findsNothing : findsOneWidget,
          );
          expect(find.text('Payment setup cancelled'), findsNothing);
          await tearDownHarness(tester, h);
        },
      );
    }
  });

  group('Today with more than 20 habits', () {
    // zinc sends 20 habits unless asked for more.
    test('the plan and the widget payload count all 25', () async {
      final h = SessionHarness(habits: manyHabits(25));
      await h.start();
      final c = DashboardController(h.session);
      await c.load();
      expect(c.plan.scheduled, 25);
      expect(widgetSchedule(c.plan, DateTime.now())['total'], 25);
      c.dispose();
      h.dispose();
    });

    for (final platform in platforms) {
      {
        testWidgets('${platform.name}: Today shows the 21st '
            'habit after scrolling', (tester) async {
          final h = SessionHarness(habits: manyHabits(25));
          await h.start();
          await pumpPushed(
            tester,
            (_) => const DashboardView(),
            platform: platform,
            harness: h,
          );

          await tester.scrollUntilVisible(
            find.text('Habit 21'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('Habit 21'), findsOneWidget);
          await tearDownHarness(tester, h);
        });
      }
    }
  });
}

class _Storefront implements StorefrontService {
  @override
  Future<StorefrontInfo> resolve() async =>
      const StorefrontInfo(platform: 'ios', countryCode: 'US');
}

/// Airwallex's card form: the user closes it, or saves a card when [saved].
class _Collector implements PaymentConsentCollector {
  final bool saved;
  _Collector({this.saved = false});
  int calls = 0;
  @override
  Future<ConsentCollectResult> collect({
    required String? customerId,
    required String? clientSecret,
  }) async {
    calls++;
    return saved
        ? ConsentCollectResult.success()
        : ConsentCollectResult.cancelled();
  }
}
