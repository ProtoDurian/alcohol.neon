import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/dashboard/row_hint.dart';
import 'package:alcohol_neon/features/habit/habit_editor_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/profile/profile_view.dart';
import 'package:alcohol_neon/features/root/authed_gate.dart';
import 'package:alcohol_neon/features/settings/timezone_picker.dart';
import 'package:alcohol_neon/features/settings/settings_view.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/glass.dart';
import 'package:alcohol_neon/widgets/glass_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';
import 'support/today.dart';

/// zinc for a user whose configuration has no default charity yet: every
/// `PUT /Configuration` echoes its body back as the saved principal.
Future<http.Response?> noDefaultCharity(http.Request r) async {
  final path = r.url.path;
  if (path.endsWith('/Configuration/me')) {
    return jsonResponse({
      'principal': {
        'id': 'cfg1',
        'timezone': 'Asia/Singapore',
        'defaultCharityId': null,
      },
      'charity': null,
    });
  }
  if (r.method == 'PUT' && path.contains('/Configuration/')) {
    return jsonResponse({'id': 'cfg1', ...jsonDecode(r.body) as Map});
  }
  return null;
}

Map<String, Object?> bodyOf(SessionHarness h, String method, String part) =>
    jsonDecode(
          h.requests
              .singleWhere(
                (r) => r.method == method && r.url.path.contains(part),
              )
              .body,
        )
        as Map<String, Object?>;

Future<void> pumpScreen(
  WidgetTester tester,
  SessionHarness harness,
  Widget screen, {
  NfcDeepLinkService? links,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionController>.value(value: harness.session),
        ChangeNotifierProvider<AuthService>.value(value: harness.auth),
        if (links != null)
          ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        navigatorObservers: [routeObserver],
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Swipes the row right to reveal Skip, then taps it: the swipe alone
/// never acts.
Future<void> swipeSkip(WidgetTester tester) async {
  await tester.drag(find.text('Read a chapter').last, const Offset(120, 0));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Skip'));
  await tester.pumpAndSettle();
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const timezoneChannel = MethodChannel('flutter_timezone');

  setUpAll(loadHarnessConfig);
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'LazyTax',
      packageName: 'cloud.durian.pichu.alcohol.neon.app',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
    messenger.setMockMethodCallHandler(timezoneChannel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(timezoneChannel, null));

  for (final edit in [true, false]) {
    testWidgets(
      'habit ${edit ? 'edit keeps its zone' : 'create uses account default'}',
      (tester) async {
        final h = SessionHarness();
        await h.start();
        await pumpScreen(
          tester,
          h,
          HabitEditorView(habitId: edit ? 'h1' : null),
        );
        if (!edit) {
          await tester.enterText(
            find.byType(TextField).first,
            'Read a chapter',
          );
        }
        final save = find.text(edit ? 'Save changes' : 'Create habit');
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        final request = h.requests.singleWhere(
          (r) =>
              r.method == (edit ? 'PUT' : 'POST') &&
              r.url.path.contains('/Habit/'),
        );
        expect(
          jsonDecode(request.body)['timezone'],
          edit ? 'America/New_York' : 'Asia/Singapore',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        h.dispose();
      },
    );
  }

  testWidgets('edit never replaces a missing habit zone with account default', (
    tester,
  ) async {
    final h = SessionHarness(
      respond: (r) async =>
          r.url.path.contains('/Habit/') && r.url.path.endsWith('/h1')
          ? jsonResponse({...habitVersion, 'timezone': null})
          : null,
    );
    await h.start();
    await pumpScreen(tester, h, const HabitEditorView(habitId: 'h1'));
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Reload the habit before saving.'), findsOneWidget);
    expect(h.requests.where((r) => r.method == 'PUT'), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets(
    'first launch with no configuration opens Today to make a habit',
    (tester) async {
      var configured = false;
      final h = SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (r.method == 'POST' && path.endsWith('/Configuration')) {
            configured = true;
            return jsonResponse({'id': 'cfg-new', 'timezone': 'UTC'});
          }
          if (path.endsWith('/Configuration/me') && !configured) {
            return jsonResponse({'title': 'Not found', 'status': 404}, 404);
          }
          if (path.endsWith('/overview')) {
            return jsonResponse({...overviewBody(), 'habits': <Object?>[]});
          }
          return null;
        },
      );
      final links = NfcDeepLinkService(links: () => const Stream.empty());
      addTearDown(links.dispose);
      await pumpScreen(tester, h, const AuthedGate(), links: links);
      expect(configured, isTrue);
      expect(find.text('Make your first habit'), findsOneWidget);
      expect(
        find.text(
          'Choose what to do and on which days. Your timezone already '
          'follows your phone.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    },
  );

  testWidgets('a habit with no stake asks for no charity and saves none', (
    tester,
  ) async {
    final h = SessionHarness(respond: noDefaultCharity);
    await h.start();
    await pumpScreen(tester, h, const HabitEditorView());
    expect(find.byIcon(Icons.volunteer_activism), findsNothing);
    expect(
      find.text(
        'Nothing happens yet when you miss a day. Add money, friends or both.',
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, 'Read a chapter');
    await tester.ensureVisible(find.text('Create habit'));
    await tester.tap(find.text('Create habit'));
    await tester.pumpAndSettle();
    final body = bodyOf(h, 'POST', '/Habit/');
    expect(body['stake'], '0');
    expect(body.containsKey('charityId'), isTrue);
    expect(body['charityId'], isNull);
    expect(
      h.requests.where(
        (r) => r.method == 'PUT' && r.url.path.contains('/Configuration/'),
      ),
      isEmpty,
      reason: 'no charity, so the default stays unset',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  for (final hasDefault in [false, true]) {
    testWidgets(
      hasDefault
          ? 'picking another charity keeps the existing default'
          : 'the first charity picked for a stake becomes the default',
      (tester) async {
        final h = SessionHarness(
          respond: (r) async {
            final path = r.url.path;
            if (path.endsWith('/consent')) {
              return jsonResponse({'hasPaymentConsent': true});
            }
            if (path.contains('/Habit/') && path.endsWith('/h1')) {
              return jsonResponse({
                ...habitVersion,
                'stake': '5',
                'charityId': null,
              });
            }
            if (path.endsWith('/Charity')) {
              return jsonResponse([
                {'id': 'ch2', 'name': 'Furkids'},
              ]);
            }
            return hasDefault ? null : noDefaultCharity(r);
          },
        );
        await h.start();
        await pumpScreen(tester, h, const HabitEditorView(habitId: 'h1'));
        final hint =
            'A charity is only needed because there’s money at stake. Your '
            'first one is remembered for next time.';
        expect(find.text(hint), hasDefault ? findsNothing : findsOneWidget);
        if (hasDefault) {
          // The habit has no charity yet, so the default fills the row.
          expect(find.text('Red Cross'), findsOneWidget);
        } else {
          await tester.scrollUntilVisible(
            find.text('Save changes'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(find.text('Save changes'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Save changes'));
          await tester.pumpAndSettle();
          // The charity row, and the save error if it's built yet.
          expect(find.text('Choose a charity'), findsWidgets);
          // The save error sits at the top of the page.
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, 3000),
          );
          await tester.pumpAndSettle();
          expect(
            find.widgetWithText(GlassBanner, 'Choose a charity'),
            findsOneWidget,
          );
          expect(h.requests.where((r) => r.method == 'PUT'), isEmpty);
        }

        final charityRow = find.byIcon(Icons.volunteer_activism);
        await tester.scrollUntilVisible(
          charityRow,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        // Centred, so the pinned title bar doesn't cover it.
        await Scrollable.ensureVisible(
          tester.element(charityRow),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(charityRow);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Furkids'));
        await tester.pumpAndSettle();
        // The row is just the charity's name, with no "Charity" label.
        expect(
          find.descendant(
            of: find.ancestor(of: charityRow, matching: find.byType(GlassRow)),
            matching: find.byType(Text),
          ),
          findsOneWidget,
        );
        expect(find.text('Furkids'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Save changes'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Save changes'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();

        expect(bodyOf(h, 'PUT', '/Habit/')['charityId'], 'ch2');
        final configPuts = h.requests.where(
          (r) => r.method == 'PUT' && r.url.path.contains('/Configuration/'),
        );
        if (hasDefault) {
          expect(configPuts, isEmpty);
          expect(h.session.config?.defaultCharityId, 'ch1');
        } else {
          expect(bodyOf(h, 'PUT', '/Configuration/'), {
            'timezone': 'Asia/Singapore',
            'defaultCharityId': 'ch2',
          });
          expect(h.session.config?.defaultCharityId, 'ch2');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        h.dispose();
      },
    );
  }

  group('proof chosen in New habit is set up after Create', () {
    SessionHarness proofHarness({int bindStatus = 200}) => SessionHarness(
      respond: (r) async {
        final path = r.url.path;
        if (r.method == 'POST' && path.endsWith('/Habit/user-1')) {
          return jsonResponse({...habitVersion, 'habitId': 'h-new'});
        }
        if (path.contains('/Habit/') && path.endsWith('/h-new')) {
          return jsonResponse({...habitVersion, 'habitId': 'h-new'});
        }
        if (path.endsWith('/Proof/plugins')) {
          return jsonResponse([
            {
              'key': 'strava',
              'name': 'Strava',
              'version': 1,
              'alwaysBound': false,
              'settingsSchema': jsonEncode({
                'properties': {
                  'sportTypes': {
                    'items': {
                      'enum': ['Run', 'Ride'],
                    },
                  },
                },
              }),
            },
          ]);
        }
        if (path.endsWith('/Strava/user-1')) {
          return jsonResponse({'connected': true});
        }
        if (r.method == 'PUT' && path.endsWith('/Proof/user-1/h-new')) {
          return bindStatus == 200
              ? jsonResponse({
                  'habitId': 'h-new',
                  'pluginKey': 'strava',
                  'pluginVersion': 1,
                  'settings': jsonDecode(r.body)['settings'],
                })
              : jsonResponse({'title': 'Try later', 'status': 503}, 503);
        }
        return null;
      },
    );

    /// Opens New habit from a launcher, so its pop result can be read.
    Future<List<bool?>> openNewHabit(
      WidgetTester tester,
      SessionHarness h,
    ) async {
      final results = <bool?>[];
      await pumpScreen(
        tester,
        h,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const HabitEditorView()),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Evening run');
      return results;
    }

    Future<void> pickRun(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.text('Complete with Strava'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Complete with Strava'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Run'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use Strava'));
      await tester.pumpAndSettle();
    }

    Future<void> create(WidgetTester tester, {bool settle = true}) async {
      await tester.scrollUntilVisible(
        find.text('Create habit'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Create habit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create habit'));
      if (settle) {
        await tester.pumpAndSettle();
        return;
      }
      // Create's spinner keeps running while the NFC sheet is open.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('Strava binds the new habit with the picked activities', (
      tester,
    ) async {
      final h = proofHarness();
      await h.start();
      final results = await openNewHabit(tester, h);
      await pickRun(tester);
      expect(
        h.requests.where((r) => r.url.path.contains('/Proof/user-1/')),
        isEmpty,
        reason: 'nothing is bound before the habit exists',
      );
      await create(tester);
      expect(bodyOf(h, 'PUT', '/Proof/user-1/h-new'), {
        'pluginKey': 'strava',
        'settings': jsonEncode({
          'sportTypes': ['Run'],
        }),
      });
      expect(results, [true]);
      expect(find.text('New habit'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a failed Strava bind keeps the habit and reopens it to edit', (
      tester,
    ) async {
      final h = proofHarness(bindStatus: 503);
      await h.start();
      final results = await openNewHabit(tester, h);
      await pickRun(tester);
      await create(tester);
      expect(results, [true], reason: 'Today reloads: the habit exists');
      expect(
        tester.widget<HabitEditorView>(find.byType(HabitEditorView)).isEdit,
        isTrue,
      );
      expect(
        find.text(
          '“Evening run” is created, but Strava isn’t set up. Try again here.',
        ),
        findsOneWidget,
      );
      expect(
        h.requests.where((r) => r.method == 'DELETE'),
        isEmpty,
        reason: 'the create is not undone',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('NFC asks to scan after Create, and Not now skips it', (
      tester,
    ) async {
      final h = proofHarness();
      await h.start();
      final results = await openNewHabit(tester, h);
      await tester.scrollUntilVisible(
        find.text('NFC tag'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Centre it: the screen's edge sits under the Create bar.
      await Scrollable.ensureVisible(
        tester.element(find.text('NFC tag')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('NFC tag'));
      await tester.pumpAndSettle();
      expect(find.text('Scan it after Create'), findsOneWidget);
      await create(tester, settle: false);
      expect(find.text('Link an NFC tag to “Evening run”'), findsOneWidget);
      expect(results, isEmpty, reason: 'still on the editor while it asks');
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(results, [true]);
      expect(find.text('Edit habit'), findsNothing);
      expect(find.textContaining('isn’t set up'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  });

  testWidgets('Settings shows no default charity and saves a timezone alone', (
    tester,
  ) async {
    final h = SessionHarness(respond: noDefaultCharity, followPhone: false);
    await h.start();
    await pumpScreen(tester, h, const SettingsView());
    expect(find.textContaining('None yet'), findsOneWidget);
    await tester.tap(find.text('Timezone').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Tokyo');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Asia/Tokyo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(bodyOf(h, 'PUT', '/Configuration/'), {
      'timezone': 'Asia/Tokyo',
      'defaultCharityId': null,
    });
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets(
    'Settings fallback keeps saved zone and explains its limited scope',
    (tester) async {
      final h = SessionHarness(respond: noDefaultCharity, followPhone: false);
      await h.start();
      await pumpScreen(tester, h, const SettingsView());
      expect(find.text('Singapore'), findsOneWidget);
      expect(find.text(timezoneDiscoveryNotice), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Singapore'), findsOneWidget);
      await tester.tap(find.text('Timezone').last);
      await tester.pumpAndSettle();
      final picker = tester.widget<TimezonePicker>(find.byType(TimezonePicker));
      expect(picker.timezones.length, greaterThan(400));
      expect(picker.selected, 'Asia/Singapore');
      await tester.enterText(find.byType(TextField), 'Tokyo');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('Asia/Tokyo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Tokyo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    },
  );

  testWidgets('a swipe opens 84 (stretching to 90 at most), Edit keeps the '
      'name in view, and a quick flick settles sooner than a slow drag', (
    tester,
  ) async {
    final h = SessionHarness(
      respond: (r) async => r.url.path.endsWith('/overview')
          ? jsonResponse(overviewBody())
          : null,
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    final row = find.text('Read a chapter').last;
    final rest = tester.getTopLeft(row).dx;
    double moved() => tester.getTopLeft(row).dx - rest;

    // Held 200 past its start: it stops 6 past the open width.
    final g = await tester.startGesture(tester.getCenter(row));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(moved(), closeTo(90, 0.01));
    await g.up();
    await tester.pumpAndSettle();
    expect(moved(), closeTo(84, 0.01));

    // Edit: the surface opens 84 but the name trails it by 24%.
    await tester.timedDrag(
      row,
      const Offset(-240, 0),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(moved(), closeTo(-84 + 84 * .24, 0.01));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(moved(), 0);

    // From about 40 open: a slow release takes over 110 ms, a flick less.
    Future<double> after110(Future<void> Function() go) async {
      await go();
      await tester.pump(); // the settle's first frame
      await tester.pump(const Duration(milliseconds: 110));
      final at = moved();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      return at;
    }

    final slow = await after110(
      () => tester.timedDrag(
        row,
        const Offset(60, 0),
        const Duration(milliseconds: 1500),
      ),
    );
    final fast = await after110(
      () => tester.fling(row, const Offset(60, 0), 3000),
    );
    expect(slow, lessThan(83.99));
    expect(fast, 84);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  for (final skip in [false, true]) {
    testWidgets('haptics only on actions: a swipe-open is silent, a saved '
        '${skip ? 'skip taps lightly twice' : 'completion buzzes'}', (
      tester,
    ) async {
      final taps = <Object?>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') taps.add(call.arguments);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      var acted = false;
      final h = SessionHarness(
        respond: (r) async {
          if (!r.url.path.endsWith('/overview')) {
            acted = true;
            return null;
          }
          return jsonResponse(
            overviewBody(
              acted ? (skip ? 'skip' : 'succeeded') : 'not_applicable',
            ),
          );
        },
      );
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      final row = find.text('Read a chapter').last;
      taps.clear();

      // Opening either side and closing: no haptic at all.
      final g = await tester.startGesture(tester.getCenter(row));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsOneWidget);
      await tester.timedDrag(
        row,
        const Offset(-240, 0),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      await tester.timedDrag(
        row,
        const Offset(120, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(taps, isEmpty);

      if (skip) {
        await swipeSkip(tester);
        // The confirm dialog's button press is silent too.
        expect(taps, isEmpty);
        await tester.tap(find.text('Skip today'));
        await tester.pumpAndSettle();
        expect(taps, [
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.lightImpact',
        ]);
      } else {
        await tester.tap(find.bySemanticsLabel('Check in Read a chapter'));
        await tester.pumpAndSettle();
        expect(taps, [
          'HapticFeedbackType.mediumImpact',
          'HapticFeedbackType.successNotification',
          'HapticFeedbackType.heavyImpact',
        ]);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  }

  for (final skip in [false, true]) {
    testWidgets(
      '${skip ? 'skip' : 'completion'} stays settled after overview failure; Retry only fetches',
      (tester) async {
        var overviewCalls = 0;
        var recover = false;
        final h = SessionHarness(
          respond: (r) async {
            if (!r.url.path.endsWith('/overview')) return null;
            overviewCalls++;
            if (overviewCalls == 1) return jsonResponse(overviewBody());
            return recover
                ? jsonResponse(overviewBody(skip ? 'skip' : 'succeeded'))
                : jsonResponse({'title': 'Offline', 'status': 503}, 503);
          },
        );
        await h.start();
        await pumpScreen(tester, h, const DashboardView());
        if (skip) {
          await swipeSkip(tester);
        } else {
          await tester.tap(find.bySemanticsLabel('Check in Read a chapter'));
          await tester.pumpAndSettle();
        }
        if (skip) {
          // The confirmation says how many skips are left.
          expect(find.textContaining('of 3 left this month'), findsOneWidget);
          await tester.tap(find.text('Skip today'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Could not refresh the dashboard'), findsOneWidget);
        expect(
          find.textContaining('do not submit the action again'),
          findsOneWidget,
        );
        // It left the list for the row of habits finished today.
        await openDoneToday(tester);
        expect(
          find.text(skip ? 'Finished today · 1' : 'Done today · 1'),
          findsOneWidget,
        );
        final status = skip
            ? find.text('Skipped')
            : find.bySemanticsLabel('Done');
        await tester.ensureVisible(status);
        expect(status, findsOneWidget);
        expect(find.bySemanticsLabel('Check in Read a chapter'), findsNothing);
        // No Undo in a normal build until zinc's undo route ships.
        expect(find.text('Undo'), findsNothing);
        // Even another failed refresh must not re-enable the successful action.
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(status, findsOneWidget);
        recover = true;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Could not refresh the dashboard'), findsNothing);
        expect(status, findsOneWidget);
        expect(
          h.requests.where(
            (r) => r.method == 'POST' && r.url.path.contains('/executions'),
          ),
          hasLength(1),
        );
        // Closing the skip confirmation refreshes Today once more.
        expect(overviewCalls, skip ? 5 : 4);
        await tester.pumpWidget(const SizedBox.shrink());
        h.dispose();
      },
    );
  }

  testWidgets('with no skips left, Skip offers the upgrade and sends nothing', (
    tester,
  ) async {
    final h = SessionHarness(
      respond: (r) async {
        if (!r.url.path.endsWith('/overview')) return null;
        // Used more than the new limit (rollout month): left stays at 0.
        return jsonResponse({...overviewBody(), 'usedSkip': 7, 'totalSkip': 5});
      },
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    expect(find.text('0/5'), findsOneWidget);
    await swipeSkip(tester);
    expect(find.text('No skips left this month'), findsOneWidget);
    expect(h.requests.where((r) => r.method == 'POST'), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('a check-in tapped in the app can be undone from the Undo bar', (
    tester,
  ) async {
    var done = false;
    final h = SessionHarness(
      respond: (r) async {
        final path = r.url.path;
        if (path.endsWith('/overview')) {
          final body = overviewBody(done ? 'succeeded' : 'not_applicable');
          final habit = (body['habits'] as List).single as Map;
          habit['canUndo'] = done;
          return jsonResponse(body);
        }
        if (path.endsWith('/v1/executions') && r.method == 'POST') {
          done = true;
          return null; // the harness acknowledges the check-in
        }
        if (path.endsWith('/v1/executions') && r.method == 'DELETE') {
          done = false;
          return jsonResponse({
            'habitId': 'h1',
            'date': '2026-11-09',
            'status': 'pending',
          });
        }
        return null;
      },
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    // Through the check's own accessibility action, as TalkBack would.
    tester.semantics.tap(find.semantics.byLabel('Check in Read a chapter'));
    // Not pumpAndSettle: the bar's 5 second countdown line would run out.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Read a chapter done'), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Undo'));
    await tester.pumpAndSettle();
    expect(
      h.requests.where(
        (r) =>
            r.method == 'DELETE' &&
            r.url.path.endsWith('/Habit/user-1/v1/executions'),
      ),
      hasLength(1),
    );
    // Open again, so it can be completed again.
    expect(find.bySemanticsLabel('Check in Read a chapter'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('an undo zinc refuses refreshes Today and says why', (
    tester,
  ) async {
    var refused = false;
    var reloads = 0;
    final h = SessionHarness(
      respond: (r) async {
        if (r.url.path.endsWith('/overview')) {
          if (refused) reloads++;
          final body = overviewBody('succeeded');
          final habit = (body['habits'] as List).single as Map;
          // Settled since the first load: zinc no longer offers undo.
          habit['canUndo'] = !refused;
          return jsonResponse(body);
        }
        if (r.method == 'DELETE') {
          refused = true;
          return jsonResponse({
            'type': 'https://zinc.test/errors/habit_day_locked',
            'title': 'Habit day locked',
            'status': 409,
            'localDate': '2026-11-09',
          }, 409);
        }
        return null;
      },
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    await openDoneToday(tester);
    await tester.tap(find.bySemanticsLabel('Done. Undo Read a chapter'));
    await tester.pumpAndSettle();
    expect(find.text('Mark “Read a chapter” as not done?'), findsOneWidget);
    await tester.tap(find.text('Mark as not done'));
    await tester.pumpAndSettle();
    expect(
      find.text('This day has settled, so it can no longer be changed.'),
      findsOneWidget,
    );
    expect(reloads, 1);
    // Still done, and the check no longer offers undo.
    expect(find.bySemanticsLabel('Done'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('failed completion stays actionable and shows action error', (
    tester,
  ) async {
    final h = SessionHarness(
      respond: (r) async => r.method == 'POST'
          ? jsonResponse({'title': 'Try later', 'status': 503}, 503)
          : null,
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    await tester.tap(find.bySemanticsLabel('Check in Read a chapter'));
    await tester.pumpAndSettle();
    expect(find.text('Try later'), findsOneWidget);
    expect(find.bySemanticsLabel('Check in Read a chapter'), findsOneWidget);
    expect(find.bySemanticsLabel('Done'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets(
    'warm NFC completion refreshes mounted dashboard on route return',
    (tester) async {
      var completed = false;
      var overviewCalls = 0;
      final stream = StreamController<Uri>();
      final links = NfcDeepLinkService(links: () => stream.stream)
        ..start(Uri.parse('https://t.test/t/'));
      addTearDown(() async {
        links.dispose();
        await stream.close();
      });
      final h = SessionHarness(
        respond: (r) async {
          if (r.url.path.contains('/NfcTag/')) {
            return jsonResponse({
              'tag': {'id': 'tag12345678', 'userId': 'user-1', 'habitId': 'h1'},
              'habitVersion': habitVersion,
              'today': '09-11-2026',
            });
          }
          if (r.method == 'POST' && r.url.path.contains('/executions')) {
            completed = true;
          }
          if (r.url.path.endsWith('/overview')) {
            overviewCalls++;
            return jsonResponse(
              overviewBody(completed ? 'succeeded' : 'not_applicable'),
            );
          }
          return null;
        },
      );
      await h.start();
      await pumpScreen(
        tester,
        h,
        const NfcTapListener(child: DashboardView()),
        links: links,
      );
      expect(find.bySemanticsLabel('Check in Read a chapter'), findsOneWidget);
      stream.add(Uri.parse('https://t.test/t/tag12345678'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Done!'), findsOneWidget);
      await tester.tap(find.text('Back to dashboard'));
      await tester.pumpAndSettle();
      await openDoneToday(tester);
      expect(find.bySemanticsLabel('Done'), findsOneWidget);
      expect(find.bySemanticsLabel('Check in Read a chapter'), findsNothing);
      expect(overviewCalls, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    },
  );

  testWidgets('tapping the streak opens the sheet at Perfect week, and '
      'Add counts what the plan has left', (tester) async {
    final h = SessionHarness(
      respond: (r) async {
        final path = r.url.path;
        if (path.endsWith('/perfect-week')) {
          const states = [
            'perfect',
            'not_perfect',
            'perfect',
            'pending',
            'pending',
            'pending',
            'rest',
          ];
          return jsonResponse({
            'today': 'd3',
            'earnsThisWeek': false,
            'eligible': true,
            'balance': 1,
            'cap': 3,
            'days': [
              for (final (i, st) in states.indexed)
                {'date': 'd$i', 'state': st},
            ],
          });
        }
        if (path.endsWith('/plans')) {
          // Asymmetric limit: 7 habits, 1 used, so "6 more".
          return jsonResponse([
            {
              'key': 'pro',
              'priceCents': 499,
              'habitsUnlimited': false,
              'habitsMax': 7,
              'skipsMonthly': 3,
              'vacationWindowsYearly': 0,
              'freezeBase': 3,
            },
          ]);
        }
        if (path.endsWith('/Subscription/user-1')) {
          return jsonResponse({'tier': 'pro', 'cancelAtPeriodEnd': false});
        }
        return null;
      },
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    expect(find.bySemanticsLabel('Add habit. 6 more on Pro'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Longest streak')));
    await tester.pumpAndSettle();
    expect(find.text('Perfect week'), findsOneWidget);
    expect(find.text('Your day'), findsOneWidget);
    // The sheet scrolled the week into view.
    expect(
      tester.getRect(find.text('Perfect week')).bottom,
      lessThan(tester.view.physicalSize.height),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  group('row actions', () {
    const hint = 'Start on the name. Swipe right for Skip, left for Edit.';
    setUp(() => RowHint.instance.value = true);

    SessionHarness twoHabits({String proof = 'manual'}) => SessionHarness(
      habits: [
        {...overviewHabit('h1', 'Read a chapter'), 'proof': proof},
        {...overviewHabit('h2', 'Walk the dog'), 'proof': 'manual'},
        overviewHabit('h3', 'Drink water', status: 'succeeded'),
      ],
    );
    List<http.Request> posts(SessionHarness h) =>
        h.requests.where((r) => r.method != 'GET').toList();
    Future<void> drag(WidgetTester tester, String name, double dx) async {
      await tester.drag(find.text(name).last, Offset(dx, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('an open habit\'s name opens Skip, Complete and Edit; Skip '
        'still asks first; a done habit goes straight to Edit', (tester) async {
      final h = twoHabits();
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      await tester.tap(find.text('Read a chapter'));
      await tester.pumpAndSettle();
      for (final label in ['Skip', 'Complete', 'Edit', 'Close']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Skip closes the panel, then asks with the skips left.
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Complete'), findsNothing);
      expect(
        find.text('This uses 1 skip. You’ll have 2 of 3 left this month.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(posts(h), isEmpty);

      // A done habit has no panel: its name opens Edit.
      await tester.tap(find.textContaining('Done today'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Drink water'));
      await tester.tap(find.text('Drink water'));
      await tester.pumpAndSettle();
      expect(find.text('Complete'), findsNothing);
      expect(find.byType(HabitEditorView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a tag habit\'s panel offers Scan tag', (tester) async {
      final h = twoHabits(proof: 'nfc');
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      await tester.tap(find.text('Read a chapter'));
      await tester.pumpAndSettle();
      expect(find.text('Scan tag'), findsOneWidget);
      expect(find.text('Complete'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a swipe only reveals: right Skip, left Edit, one row at a '
        'time, closed by a short drag or a tap elsewhere', (tester) async {
      final h = twoHabits();
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      expect(find.text(hint), findsOneWidget);

      // Under the 32 threshold it springs back.
      await drag(tester, 'Read a chapter', 25);
      expect(find.text('Skip'), findsNothing);
      expect(find.text(hint), findsOneWidget);

      await drag(tester, 'Read a chapter', 120);
      expect(find.text('Skip'), findsOneWidget);
      // Nothing acted on release, and the first reveal retires the hint.
      expect(find.textContaining('left this month'), findsNothing);
      expect(posts(h), isEmpty);
      expect(find.text(hint), findsNothing);
      expect(
        tester.getTopLeft(find.text('Read a chapter')).dx -
            tester.getTopLeft(find.text('Walk the dog')).dx,
        84,
      );

      // Opening another row closes the first.
      await drag(tester, 'Walk the dog', -120);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);

      // A tap elsewhere closes it without acting.
      await tester.tap(find.text('To do'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsNothing);
      expect(find.byType(HabitEditorView), findsNothing);

      // Edit, once revealed, opens the habit.
      await drag(tester, 'Walk the dog', -120);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitEditorView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a drag from the system back-gesture edge is left to the '
        'system', (tester) async {
      final h = twoHabits();
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      tester.view.systemGestureInsets = const FakeViewPadding(left: 30);
      addTearDown(tester.view.resetSystemGestureInsets);
      await tester.pump();
      final y = tester.getCenter(find.text('Read a chapter')).dy;
      await tester.dragFrom(Offset(20, y), const Offset(140, 0));
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsNothing);
      // The same drag from inside the row reveals Skip.
      await tester.dragFrom(Offset(40, y), const Offset(140, 0));
      await tester.pumpAndSettle();
      expect(find.text('Skip'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('Got it retires the hint', (tester) async {
      final h = twoHabits();
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text(hint), findsNothing);
      expect(RowHint.instance.value, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  });

  testWidgets('week strip: the picked day gets the ink tile, today keeps its '
      'accent, and each day reads its full date', (tester) async {
    final h = SessionHarness(
      respond: (r) async {
        if (r.url.path.endsWith('/perfect-week')) {
          // Today is d3; d0 and d2 are perfect, d1 is not.
          const states = ['perfect', 'not_perfect', 'perfect', 'pending'];
          return jsonResponse({
            'today': 'd3',
            'earnsThisWeek': false,
            'eligible': true,
            'balance': 1,
            'cap': 3,
            'days': [
              for (final (i, st) in [
                ...states,
                'pending',
                'pending',
                'rest',
              ].indexed)
                {'date': 'd$i', 'state': st},
            ],
          });
        }
        return null;
      },
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    final theme = Theme.of(tester.element(find.byType(DashboardView)));
    final ink = theme.colorScheme.onSurface;
    final accent = GlassTokens.of(
      tester.element(find.byType(DashboardView)),
    ).accent;
    Finder day(Pattern label) => find.bySemanticsLabel(label);
    BoxDecoration tile(Finder cell) =>
        tester
                .widget<AnimatedContainer>(
                  find.descendant(
                    of: cell,
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .decoration!
            as BoxDecoration;
    final today = day(RegExp(r'^Today, \w+day, \d+ \w+$'));
    final perfect = day(RegExp(r'^\w+day, \d+ \w+, a perfect day$'));
    expect(today, findsOneWidget);
    // Yesterday and 3 days ago, not 2 days ago.
    expect(perfect, findsNWidgets(2));
    expect(
      tester.getSemantics(today).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(tile(today).color, ink);
    expect(
      tester.getSize(
        find.descendant(of: today, matching: find.byType(AnimatedContainer)),
      ),
      const Size(32, 32),
    );
    expect(tile(today).borderRadius, BorderRadius.circular(10));
    expect(tester.getSize(today).height, greaterThanOrEqualTo(56));

    // Pick yesterday: it takes the tile; Today keeps its accent label.
    final yesterday = perfect.last;
    await tester.tap(yesterday);
    await tester.pumpAndSettle();
    final picked = day(RegExp(r'a perfect day$')).last;
    expect(
      tester.getSemantics(picked).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(tile(picked).color, ink);
    expect(
      tester.getSemantics(today).flagsCollection.isSelected,
      Tristate.isFalse,
    );
    expect(tile(today).color!.a, 0);
    final label = tester.widget<Text>(
      find.descendant(of: today, matching: find.text('Today')),
    );
    expect(label.style!.color, accent);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('week strip: the tile grows to 36 at 130% text', (tester) async {
    final h = SessionHarness();
    await h.start();
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(tester, h, const DashboardView());
    final today = find.bySemanticsLabel(RegExp(r'^Today, '));
    expect(
      tester.getSize(
        find.descendant(of: today, matching: find.byType(AnimatedContainer)),
      ),
      const Size(36, 36),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  group('freezes', () {
    final plansV2 = [
      for (final (key, price, base) in [
        ('free', 0, 0),
        // Asymmetric numbers: nothing may come from hard-coded 3 and 5.
        ('pro', 499, 4),
        ('ultimate', 999, 9),
      ])
        {
          'key': key,
          'priceCents': price,
          'habitsUnlimited': false,
          'skipsMonthly': 3,
          'vacationWindowsYearly': 0,
          'freezeBase': base,
          'freezePolicy': 'starter-weekly-v1',
        },
    ];

    Future<SessionHarness> pumpToday(
      WidgetTester tester,
      Future<http.Response> Function() protection,
    ) async {
      final h = SessionHarness(
        respond: (r) async {
          if (r.url.path.contains('/Protection/')) return protection();
          if (r.url.path.endsWith('/plans')) return jsonResponse(plansV2);
          return null;
        },
      );
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      return h;
    }

    Future<void> openSheet(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Freezes'));
      await tester.tap(find.text('Freezes'));
      await tester.pumpAndSettle();
    }

    testWidgets('FreePolicy_ShowsNoFreezesNotZeroSlashZero', (tester) async {
      final h = await pumpToday(
        tester,
        () async => jsonResponse({
          'balance': 0,
          'cap': 0,
          'freezePolicy': 'starter-weekly-v1',
        }),
      );
      expect(find.text('0/0'), findsNothing);
      expect(find.text('None'), findsOneWidget);
      expect(find.bySemanticsLabel('No freezes on your plan'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets(
      'PaidPolicy_ExplainsOneTimeGrantAndOnePerAccountWeek_NoStreakBonus',
      (tester) async {
        final h = await pumpToday(
          tester,
          () async => jsonResponse({
            'balance': 0,
            'cap': 4,
            'freezePolicy': 'starter-weekly-v1',
          }),
        );
        // Exhausted still shows the real cap.
        expect(find.text('0/4'), findsOneWidget);
        expect(
          find.bySemanticsLabel('0 of 4 freezes available'),
          findsOneWidget,
        );
        await openSheet(tester);
        expect(find.text('0 of 4 available'), findsOneWidget);
        expect(find.text('Start once, then earn'), findsOneWidget);
        final rules = find.textContaining(
          'Pro starts with 4; Ultimate starts with 9.',
        );
        expect(rules, findsOneWidget);
        final text = tester.widget<Text>(rules).data!;
        expect(
          text,
          contains('Your first upgrade from Pro to Ultimate adds 5.'),
        );
        expect(text, contains('once per account, not every renewal'));
        expect(text, contains('Earn 1 for a perfect Sunday–Saturday week'));
        expect(text, isNot(contains('streak')));
        expect(text, isNot(contains('month')));
        await tester.pumpWidget(const SizedBox.shrink());
        h.dispose();
      },
    );

    testWidgets('OldServer_MissingPolicyDecodesAndMakesNoV2Promise', (
      tester,
    ) async {
      final h = await pumpToday(
        tester,
        () async => jsonResponse({'balance': 2, 'cap': 14}),
      );
      expect(find.text('2/14'), findsOneWidget);
      await openSheet(tester);
      // zinc's old policy keeps its old explanation.
      expect(
        find.textContaining('the cap grows as your streak'),
        findsOneWidget,
      );
      expect(find.text('Start once, then earn'), findsNothing);
      expect(find.textContaining('perfect'), findsNothing);
      expect(find.textContaining('starts with'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('UnknownPolicy_DoesNotClaimKnownEarningRules', (tester) async {
      final h = await pumpToday(
        tester,
        () async =>
            jsonResponse({'balance': 2, 'cap': 7, 'freezePolicy': 'later-v9'}),
      );
      expect(find.text('2/7'), findsOneWidget);
      await openSheet(tester);
      expect(
        find.text(
          'Automatic protection for missed days. Availability depends '
          'on your plan.',
        ),
        findsOneWidget,
      );
      expect(find.text('Start once, then earn'), findsNothing);
      expect(find.textContaining('perfect'), findsNothing);
      expect(find.textContaining('cap grows'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a failed first load never shows 0, and Retry loads it', (
      tester,
    ) async {
      var ok = false;
      final h = await pumpToday(
        tester,
        () async => ok
            ? jsonResponse({
                'balance': 1,
                'cap': 4,
                'freezePolicy': 'starter-weekly-v1',
              })
            : jsonResponse({'title': 'Down', 'status': 503}, 503),
      );
      expect(find.text('0/4'), findsNothing);
      expect(find.text('0/0'), findsNothing);
      expect(
        find.bySemanticsLabel('Freeze balance unavailable'),
        findsOneWidget,
      );
      await openSheet(tester);
      expect(find.text('Balance unavailable'), findsOneWidget);
      ok = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 4 available'), findsOneWidget);
      expect(find.text('Balance unavailable'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a failed refresh keeps the old balance, labelled', (
      tester,
    ) async {
      var fail = false;
      final h = await pumpToday(
        tester,
        () async => fail
            ? jsonResponse({'title': 'Down', 'status': 503}, 503)
            : jsonResponse({'balance': 3, 'cap': 4}),
      );
      await openSheet(tester);
      expect(find.textContaining('Last updated balance'), findsNothing);
      // Closing the sheet refreshes Today; that refresh fails.
      fail = true;
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('3/4'), findsOneWidget);
      await openSheet(tester);
      expect(find.text('3 of 4 available'), findsOneWidget);
      expect(find.textContaining('Last updated balance'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Last updated balance'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  });

  testWidgets('no friends: Invite on the summary opens the circle with your '
      'ring; no week until zinc answers', (tester) async {
    final h = SessionHarness(
      respond: (r) async => r.url.path.endsWith('/Friend/user-1/today')
          ? jsonResponse([
              {
                'userId': 'user-1',
                'username': 'me',
                'isSelf': true,
                'date': '2026-11-29',
                'doneCount': 0,
                'scheduledCount': 1,
              },
            ])
          : null,
    );
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    expect(find.bySemanticsLabel('Invite a friend'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Perfect week')), findsNothing);
    await tester.tap(find.bySemanticsLabel('Invite a friend'));
    await tester.pumpAndSettle();
    expect(find.text('Your circle today'), findsOneWidget);
    expect(find.bySemanticsLabel('You, 0 percent done today'), findsOneWidget);
    // The sheet's own Invite circle, beside the summary's.
    expect(find.bySemanticsLabel('Invite a friend'), findsNWidgets(2));
    expect(find.text('Perfect week'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('friends failed to load: your ring but no Invite', (
    tester,
  ) async {
    final h = SessionHarness();
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    expect(find.bySemanticsLabel('Invite a friend'), findsNothing);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^0 of 1 done')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('You, 0 percent done today'), findsOneWidget);
    expect(find.bySemanticsLabel('Invite a friend'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  for (final debt in ['8.50', '0.00']) {
    final owes = debt != '0.00';
    testWidgets(
      'owed $debt: Me has ${owes ? 'a dot and an Owed row' : 'no dot '
                'and no Owed row'}',
      (tester) async {
        final h = SessionHarness(
          respond: (r) async => r.url.path.endsWith('/overview')
              ? jsonResponse({...overviewBody(), 'totalDebt': debt})
              : null,
        );
        await h.start();
        // A phone with a notch and a home bar, as Today is really laid out.
        tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
        addTearDown(tester.view.resetPadding);
        await pumpScreen(tester, h, const DashboardView());
        // Today itself no longer shows what is owed.
        expect(find.textContaining('owed'), findsNothing);
        await tester.tap(
          find.bySemanticsLabel(owes ? 'Me. You owe money' : 'Me'),
        );
        await tester.pumpAndSettle();
        // Profile's Stakes group, where Owed goes, below Colour and Visits.
        final stakes = find.text('Who hears when you miss');
        await tester.scrollUntilVisible(
          stakes,
          200,
          scrollable: find
              .descendant(
                of: find.byType(ProfileView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(stakes, findsOneWidget);
        expect(find.text('Owed'), owes ? findsOneWidget : findsNothing);
        expect(find.text(r'$8.50'), owes ? findsOneWidget : findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        h.dispose();
      },
    );
  }
}
