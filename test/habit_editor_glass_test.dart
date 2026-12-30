import 'dart:convert';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/habit/create_habit_view.dart';
import 'package:alcohol_neon/features/habit/flow_widgets.dart';
import 'package:alcohol_neon/features/habit/habit_editor_view.dart';
import 'package:alcohol_neon/features/habit/time_panel.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/root/authed_gate.dart';
import 'package:alcohol_neon/features/strava/strava_proof_tile.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:alcohol_neon/widgets/glass_list.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

const platforms = [TargetPlatform.iOS, TargetPlatform.android];

Future<void> pumpApp(
  WidgetTester tester,
  SessionHarness h,
  Widget home, {
  required TargetPlatform platform,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final links = NfcDeepLinkService(links: () => const Stream.empty());
  addTearDown(links.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionController>.value(value: h.session),
        ChangeNotifierProvider<AuthService>.value(value: h.auth),
        ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
      ],
      child: MaterialApp(
        theme: AppTheme.light.copyWith(platform: platform),
        navigatorObservers: [routeObserver],
        home: home,
      ),
    ),
  );
  await settle(tester);
}

/// Today keeps animating its countdown, so step time instead of settling.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> finish(WidgetTester tester, SessionHarness h) async {
  await tester.pumpWidget(const SizedBox.shrink());
  h.dispose();
}

/// 15 open habits; [done15] marks the last one checked in, and undoable.
List<Map<String, Object?>> longList({bool done15 = false}) => [
  for (var i = 1; i <= 15; i++)
    {
      ...overviewHabit(
        'h$i',
        'Habit $i',
        status: done15 && i == 15 ? 'succeeded' : 'pending',
      ),
      'canUndo': done15 && i == 15,
    },
];

ModalRoute<dynamic> editorRoute(WidgetTester tester) =>
    ModalRoute.of(tester.element(find.byType(HabitEditorView)))!;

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

  testWidgets('a stake × is its own button for VoiceOver and TalkBack', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final h = SessionHarness();
    await h.start();
    await pumpApp(
      tester,
      h,
      const HabitEditorView(),
      platform: TargetPlatform.iOS,
    );
    await tester.tap(find.text('Add a stake'));
    await settle(tester);
    await tester.tap(find.text('Money'));
    await settle(tester);
    await tester.tap(find.text('\$1'));
    await settle(tester);
    await tester.tap(find.text('Set stake'));
    await settle(tester);
    expect(find.text('Money'), findsOneWidget);

    final x = tester.getSemantics(find.byIcon(Icons.close_rounded));
    expect(x.label, 'Remove money stake');
    expect(x.flagsCollection.isButton, isTrue);
    // A screen reader's double-tap on the × removes the stake; it must not
    // run the row's action, which opens the amount keypad.
    tester.semantics.tap(find.semantics.byLabel('Remove money stake'));
    await settle(tester);
    expect(find.text('Set your stake'), findsNothing);
    expect(find.text('Money'), findsNothing);

    await finish(tester, h);
    semantics.dispose();
  });

  for (final platform in platforms) {
    final ios = platform == TargetPlatform.iOS;

    testWidgets('${platform.name}: Today opens New habit as '
        '${ios ? 'a page sheet' : 'a full-screen page'}, and a habit pushed', (
      tester,
    ) async {
      final h = SessionHarness();
      await pumpApp(tester, h, const AuthedGate(), platform: platform);

      await tester.tap(find.bySemanticsLabel(RegExp('^Add habit')));
      await settle(tester);
      final create = ModalRoute.of(
        tester.element(find.byType(CreateHabitView)),
      )!;
      if (ios) {
        expect(create, isA<CupertinoSheetRoute<bool>>());
      } else {
        expect((create as MaterialPageRoute).fullscreenDialog, isTrue);
      }
      // An untouched flow closes without asking.
      await tester.tap(find.bySemanticsLabel('Close').last);
      await settle(tester);
      expect(find.byType(CreateHabitView), findsNothing);

      // An open habit's name opens its actions; Edit pushes the habit.
      await tester.tap(find.text('Read a chapter').first);
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Edit'));
      await settle(tester);
      final edit = editorRoute(tester);
      expect(edit, isA<MaterialPageRoute<bool>>());
      expect((edit as MaterialPageRoute).fullscreenDialog, isFalse);
      await finish(tester, h);
    });

    testWidgets('${platform.name}: Add habit stays above a long list', (
      tester,
    ) async {
      final h = SessionHarness(habits: longList());
      await pumpApp(tester, h, const AuthedGate(), platform: platform);
      final add = find.bySemanticsLabel(RegExp('^Add habit'));
      expect(add, findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
      await settle(tester);
      // Back at the end, and nothing ends under it.
      expect(add, findsOneWidget);
      final top = tester.getRect(add).top;
      expect(tester.getRect(find.text('Habit 15')).bottom, lessThan(top));
      expect(tester.getRect(find.text('Vacation')).bottom, lessThan(top));
      await finish(tester, h);
    });

    testWidgets('${platform.name}: Reminder time opens the reminder panel', (
      tester,
    ) async {
      final h = SessionHarness();
      await h.start();
      await pumpApp(tester, h, const HabitEditorView(), platform: platform);
      await tester.tap(find.text('Reminder time'));
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPanel), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(ReminderPanel),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReminderPanel), findsNothing);
      expect(find.text('Off'), findsOneWidget);
      await finish(tester, h);
    });
  }

  testWidgets('day toggles and Pause save with the habit', (tester) async {
    final h = SessionHarness();
    await h.start();
    await pumpApp(
      tester,
      h,
      const HabitEditorView(habitId: 'h1'),
      platform: TargetPlatform.android,
    );
    expect(find.textContaining('Mon · at '), findsOneWidget);
    // An edit loads the saved reminder; the habit time stays unset, so the
    // reminder is a fixed time.
    expect(find.text('Anytime'), findsOneWidget);
    expect(find.text('Fixed · 10:00 PM'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Wednesday'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Mon, Wed · at '), findsOneWidget);

    // Turning the reminder off leaves the habit with no time at all.
    await tester.scrollUntilVisible(
      find.text('Reminder time'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Reminder time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Pause this habit'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final put = h.requests.singleWhere(
      (r) => r.method == 'PUT' && r.url.path.contains('/Habit/'),
    );
    final body = jsonDecode(put.body) as Map<String, Object?>;
    expect(body['daysOfWeek'], ['Monday', 'Wednesday']);
    expect(body['enabled'], isFalse);
    expect(body['notificationTime'], isNull);
    expect(body['habitTime'], isNull);
    expect(body.containsKey('deadlineTime'), isFalse);
    await finish(tester, h);
  });

  testWidgets('stakes off: an old money stake is hidden, needs no card, and '
      'saves unchanged', (tester) async {
    stakesOff();
    final h = SessionHarness(
      respond: (r) async => r.url.path.endsWith('/Habit/user-1/h1')
          ? jsonResponse({...habitVersion, 'stake': '5'})
          : null,
    );
    await h.start();
    expect(h.session.hasPaymentConsent, isFalse);
    await pumpApp(
      tester,
      h,
      const HabitEditorView(habitId: 'h1'),
      platform: TargetPlatform.iOS,
    );
    await tester.scrollUntilVisible(
      find.text('Pause this habit'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.widgetWithText(GlassRow, 'Money'), findsNothing);
    expect(find.text('USD 5.00'), findsNothing);
    expect(find.text('Red Cross'), findsNothing);
    expect(
      find.textContaining(RegExp('stake|charit|charge', caseSensitive: false)),
      findsNothing,
    );
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Add a card to stake'), findsNothing);
    final put = h.requests.singleWhere(
      (r) => r.method == 'PUT' && r.url.path.contains('/Habit/'),
    );
    final body = jsonDecode(put.body) as Map<String, Object?>;
    expect(body['stake'], '5');
    expect(body['charityId'], 'ch1');
    expect(find.byType(HabitEditorView), findsNothing, reason: 'saved');
    await finish(tester, h);
  });

  group('Edit: habit time and a reminder before it', () {
    /// zinc's habit h1 saved with these two clocks.
    SessionHarness saved(String? habitTime, String? notificationTime) =>
        SessionHarness(
          respond: (r) async =>
              r.method == 'GET' && r.url.path.endsWith('/Habit/user-1/h1')
              ? jsonResponse({
                  ...habitVersion,
                  'habitTime': habitTime,
                  'notificationTime': notificationTime,
                })
              : null,
        );

    Future<void> open(WidgetTester tester, SessionHarness h) async {
      await h.start();
      await pumpApp(
        tester,
        h,
        const HabitEditorView(habitId: 'h1'),
        platform: TargetPlatform.android,
      );
      await tester.scrollUntilVisible(
        find.text('Reminder time'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }

    /// Opens Habit time, moves the hour wheel by [hours] and taps Done.
    Future<void> moveHabit(WidgetTester tester, int hours) async {
      await tester.tap(find.text('Habit time'));
      await tester.pumpAndSettle();
      for (var i = 0; i < hours; i++) {
        tester.semantics.increase(find.semantics.byLabel('Hour'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }

    Future<Map<String, Object?>> save(
      WidgetTester tester,
      SessionHarness h,
    ) async {
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      final put = h.requests.singleWhere(
        (r) => r.method == 'PUT' && r.url.path.contains('/Habit/'),
      );
      return jsonDecode(put.body) as Map<String, Object?>;
    }

    testWidgets('a 15-minute gap is a lead that follows the habit to 8:00', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final h = saved('07:00', '06:45:00');
      await open(tester, h);
      expect(find.text('7:00 AM'), findsOneWidget);
      expect(find.text('15 min before · 6:45 AM'), findsOneWidget);

      await moveHabit(tester, 1);
      expect(find.text('8:00 AM'), findsOneWidget);
      expect(find.text('15 min before · 7:45 AM'), findsOneWidget);

      // Reopening the reminder still shows the lead.
      await tester.tap(find.text('Reminder time'));
      await tester.pumpAndSettle();
      expect(
        find.semantics.byLabel('Minutes before').evaluate().single.value,
        '15 min before',
      );
      expect(find.text('Reminder at 7:45 AM'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      final body = await save(tester, h);
      expect(body['habitTime'], '08:00');
      expect(body['notificationTime'], '07:45:00');
      await finish(tester, h);
      semantics.dispose();
    });

    testWidgets('a 20-minute gap stays a fixed time when the habit moves', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final h = saved('07:00', '06:40:00');
      await open(tester, h);
      expect(find.text('Fixed · 6:40 AM'), findsOneWidget);

      await moveHabit(tester, 1);
      expect(find.text('8:00 AM'), findsOneWidget);
      expect(find.text('Fixed · 6:40 AM'), findsOneWidget);

      final body = await save(tester, h);
      expect(body['habitTime'], '08:00');
      expect(body['notificationTime'], '06:40:00');
      await finish(tester, h);
      semantics.dispose();
    });

    testWidgets('Anytime turns a lead off and says so', (tester) async {
      final h = saved('07:00', '06:45:00');
      await open(tester, h);
      await tester.tap(find.text('Habit time'));
      await tester.pumpAndSettle();
      expect(find.text('Anytime turns off the lead reminder.'), findsOneWidget);
      await tester.tap(find.text('Anytime'));
      await tester.pumpAndSettle();
      expect(find.text('Anytime'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(
        find.text('Reminder off. You can set a fixed time.'),
        findsOneWidget,
      );

      final body = await save(tester, h);
      expect(body['habitTime'], isNull);
      expect(body['notificationTime'], isNull);
      await finish(tester, h);
    });
  });

  testWidgets('iOS: Delete habit asks with an action sheet first', (
    tester,
  ) async {
    final h = SessionHarness();
    await h.start();
    await pumpApp(
      tester,
      h,
      const HabitEditorView(habitId: 'h1'),
      platform: TargetPlatform.iOS,
    );
    await tester.scrollUntilVisible(
      find.text('Delete habit'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Delete habit'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsOneWidget);
    expect(h.requests.where((r) => r.method == 'DELETE'), isEmpty);

    await tester.tap(
      find.descendant(
        of: find.byType(CupertinoActionSheet),
        matching: find.text('Delete habit'),
      ),
    );
    await tester.pumpAndSettle();
    expect(h.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    await finish(tester, h);
  });

  group('New habit: Tell my friends', () {
    /// zinc for a new habit "h9" with friends mei and sam; [stakePuts]
    /// answers each FriendStake PUT in turn (true = 200, false = 500).
    SessionHarness harness(List<bool> stakePuts) {
      var put = 0;
      return SessionHarness(
        respond: (r) async {
          final path = r.url.path;
          if (r.method == 'POST' && path.endsWith('/Habit/user-1')) {
            return jsonResponse({...habitVersion, 'habitId': 'h9'});
          }
          if (path.endsWith('/Friend/user-1')) {
            return jsonResponse([
              {'userId': 'u-mei', 'username': 'mei'},
              {'userId': 'u-sam', 'username': 'sam'},
            ]);
          }
          if (r.method == 'GET' && path.endsWith('/Habit/user-1/h9')) {
            return jsonResponse({...habitVersion, 'habitId': 'h9'});
          }
          if (r.method == 'GET' && path.endsWith('/FriendStake/user-1/h9')) {
            return jsonResponse({'habitId': 'h9', 'friends': []});
          }
          if (r.method == 'PUT' && path.contains('/FriendStake/')) {
            final ok = put < stakePuts.length && stakePuts[put];
            put++;
            return ok
                ? jsonResponse({'habitId': 'h9', 'friends': []})
                : jsonResponse({'title': 'Server error', 'status': 500}, 500);
          }
          return null;
        },
      );
    }

    /// Opens Add a stake and picks [kind] from the type list.
    Future<void> addStake(WidgetTester tester, String kind) async {
      await tester.scrollUntilVisible(
        find.text('Add a stake'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Clear of the docked Create button.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a stake'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kind));
      await tester.pumpAndSettle();
    }

    Iterable<http.Request> calls(SessionHarness h, String method, String p) =>
        h.requests.where((r) => r.method == method && r.url.path.endsWith(p));

    /// Opens New habit from a page, names it, picks mei, and taps Create.
    Future<void> createWithMei(
      WidgetTester tester,
      SessionHarness h,
      TargetPlatform platform,
    ) async {
      await h.start();
      await pumpApp(
        tester,
        h,
        Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<bool>(
                  builder: (_) => const HabitEditorView(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        platform: platform,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Evening walk');
      await addStake(tester, 'Tell my friends');
      await tester.tap(find.text('mei'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CtaButton, 'Done'));
      await tester.pumpAndSettle();
      expect(find.textContaining('friends told if you miss'), findsOneWidget);
      await tester.tap(find.text('Create habit'));
      await settle(tester);
    }

    for (final platform in platforms) {
      testWidgets('${platform.name}: Create saves the picked friends on the '
          'new habit', (tester) async {
        final h = harness([true]);
        await createWithMei(tester, h, platform);

        expect(calls(h, 'POST', '/Habit/user-1'), hasLength(1));
        final put = calls(h, 'PUT', '/FriendStake/user-1/h9').single;
        expect(jsonDecode(put.body), {
          'friendUserIds': ['u-mei'],
        });
        expect(find.byType(HabitEditorView), findsNothing);
        await finish(tester, h);
      });

      testWidgets('${platform.name}: when friends fail to save, Try again '
          'saves them without creating the habit twice', (tester) async {
        final h = harness([false, true]);
        await createWithMei(tester, h, platform);

        expect(find.text('Couldn’t save your friends'), findsOneWidget);
        await tester.tap(find.text('Try again'));
        await settle(tester);

        expect(calls(h, 'PUT', '/FriendStake/user-1/h9'), hasLength(2));
        expect(calls(h, 'POST', '/Habit/user-1'), hasLength(1));
        expect(find.byType(HabitEditorView), findsNothing);
        await finish(tester, h);
      });

      testWidgets('${platform.name}: closing the sheet opens the new habit to '
          'retry friends there', (tester) async {
        final h = harness([false]);
        await createWithMei(tester, h, platform);

        // Over the sheet: the barrier closes it.
        await tester.tapAt(const Offset(10, 10));
        await settle(tester);

        expect(
          find.textContaining('your friends aren’t set up'),
          findsOneWidget,
        );
        expect(find.text('Edit habit'), findsWidgets);
        await tester.scrollUntilVisible(
          find.text('Add a stake'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Add a stake'), findsOneWidget);
        expect(calls(h, 'POST', '/Habit/user-1'), hasLength(1));
        await finish(tester, h);
      });

      testWidgets('${platform.name}: Add a stake lists the stake types first; '
          'only Money opens the amount input', (tester) async {
        final h = harness(const []);
        await h.start();
        await pumpApp(tester, h, const HabitEditorView(), platform: platform);
        await tester.scrollUntilVisible(
          find.text('Add a stake'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Add a stake'));
        await tester.pumpAndSettle();

        expect(find.text('Money'), findsOneWidget);
        expect(find.text('Tell my friends'), findsOneWidget);
        expect(find.text('Set stake'), findsNothing);

        await tester.tap(find.text('Money'));
        await tester.pumpAndSettle();
        expect(find.text('Set stake'), findsOneWidget);
        await finish(tester, h);
      });

      testWidgets('${platform.name}: a new habit saves with money and '
          'friends', (tester) async {
        final base = harness([true]);
        final h = SessionHarness(
          respond: (r) async {
            if (r.url.path.endsWith('/consent')) {
              return jsonResponse({'hasPaymentConsent': true});
            }
            return base.respond!(r);
          },
        );
        await h.start();
        await pumpApp(tester, h, const HabitEditorView(), platform: platform);
        await tester.enterText(find.byType(TextField).first, 'Evening walk');
        await addStake(tester, 'Money');
        await tester.tap(find.text('\$5'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Set stake'));
        await tester.pumpAndSettle();
        await addStake(tester, 'Tell my friends');
        await tester.tap(find.text('mei'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(CtaButton, 'Done'));
        await tester.pumpAndSettle();

        expect(find.text('USD 5.00'), findsOneWidget);
        expect(find.text('Add a stake'), findsNothing);
        await tester.tap(find.text('Create habit'));
        await settle(tester);

        final post = calls(h, 'POST', '/Habit/user-1').single;
        final body = jsonDecode(post.body) as Map<String, Object?>;
        expect(double.parse(body['stake']! as String), 5);
        expect(body['charityId'], 'ch1');
        final put = calls(h, 'PUT', '/FriendStake/user-1/h9').single;
        expect(jsonDecode(put.body), {
          'friendUserIds': ['u-mei'],
        });
        await finish(tester, h);
        base.dispose();
      });

      testWidgets('${platform.name}: Edit shows an existing money stake and '
          'friends as their own rows', (tester) async {
        final h = SessionHarness(
          respond: (r) async {
            final path = r.url.path;
            if (path.endsWith('/Habit/user-1/h1')) {
              return jsonResponse({...habitVersion, 'stake': '5'});
            }
            if (path.endsWith('/FriendStake/user-1/h1')) {
              return jsonResponse({
                'habitId': 'h1',
                'friends': [
                  {'userId': 'u-mei', 'username': 'mei'},
                ],
              });
            }
            return null;
          },
        );
        await h.start();
        await pumpApp(
          tester,
          h,
          const HabitEditorView(habitId: 'h1'),
          platform: platform,
        );
        await tester.scrollUntilVisible(
          find.text('Tell my friends'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.widgetWithText(GlassRow, 'Money'), findsOneWidget);
        expect(find.text('USD 5.00'), findsOneWidget);
        expect(
          find.widgetWithText(GlassRow, 'Tell my friends'),
          findsOneWidget,
        );
        expect(find.text('mei'), findsOneWidget);
        // Both types are on the habit, so there's nothing left to add.
        expect(find.text('Add a stake'), findsNothing);
        await finish(tester, h);
      });
    }
  });

  group('picture', () {
    /// Opens Edit on habit h1 ("Read a chapter") saved with [pictureKey].
    Future<SessionHarness> openEdit(
      WidgetTester tester,
      String? pictureKey,
    ) async {
      final h = SessionHarness(
        respond: (r) async => r.url.path.endsWith('/h1')
            ? jsonResponse({...habitVersion, 'pictureKey': pictureKey})
            : null,
      );
      await h.start();
      await pumpApp(
        tester,
        h,
        const HabitEditorView(habitId: 'h1'),
        platform: TargetPlatform.iOS,
      );
      return h;
    }

    Future<Map<String, Object?>> save(
      WidgetTester tester,
      SessionHarness h,
    ) async {
      await tester.tap(find.text('Save changes'));
      await settle(tester);
      final put = h.requests.where(
        (r) => r.method == 'PUT' && r.url.path.endsWith('/Habit/user-1/h1'),
      );
      return jsonDecode(put.single.body) as Map<String, Object?>;
    }

    testWidgets('a saved picture survives a rename', (tester) async {
      final h = await openEdit(tester, 'gym');
      expect(find.text('Chosen: Gym'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Morning run');
      await settle(tester);
      expect(find.text('Chosen: Gym'), findsOneWidget);
      expect((await save(tester, h))['pictureKey'], 'gym');
      await finish(tester, h);
    });

    testWidgets('an older habit shows its name match, saved by Save changes', (
      tester,
    ) async {
      final h = await openEdit(tester, null);
      expect(find.text('Suggested: Read'), findsOneWidget);
      expect(
        h.requests.where((r) => r.method == 'PUT'),
        isEmpty,
        reason: 'opening Edit saves nothing',
      );
      expect((await save(tester, h))['pictureKey'], 'read');
      await finish(tester, h);
    });

    testWidgets('an unknown key shows Default and is kept on other edits', (
      tester,
    ) async {
      final h = await openEdit(tester, 'surfing');
      expect(find.text('Using default picture'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Morning run');
      await settle(tester);
      expect(find.text('Using default picture'), findsOneWidget);
      // Null keeps the saved key.
      expect((await save(tester, h))['pictureKey'], isNull);
      await finish(tester, h);
    });

    testWidgets('picking a picture replaces an unknown key', (tester) async {
      final h = await openEdit(tester, 'surfing');
      await tester.tap(find.bySemanticsLabel('Change picture, Sloth'));
      await settle(tester);
      final walk = find.bySemanticsLabel('Walk');
      await tester.ensureVisible(walk);
      await tester.tap(walk);
      await settle(tester);
      expect(find.text('Chosen: Walk'), findsOneWidget);
      expect((await save(tester, h))['pictureKey'], 'walk');
      await finish(tester, h);
    });
  });

  testWidgets('Edit picks Strava activities in a sheet: Cancel keeps the '
      'saved ones, Use Strava saves at once', (tester) async {
    final h = SessionHarness(
      respond: (r) async {
        final p = r.url.path;
        if (p.endsWith('/Proof/plugins')) {
          return jsonResponse([
            {
              'key': 'strava',
              'version': 1,
              'alwaysBound': false,
              'settingsSchema': jsonEncode({
                'properties': {
                  'sportTypes': {
                    'items': {
                      'enum': ['Ride', 'Run', 'Snowboard', 'SnowKite'],
                    },
                  },
                },
              }),
            },
          ]);
        }
        if (p.endsWith('/Strava/user-1')) {
          return jsonResponse({'connected': true});
        }
        if (p.endsWith('/Proof/user-1/h1')) {
          return jsonResponse({
            'habitId': 'h1',
            'pluginVersion': 1,
            'pluginKey': 'strava',
            'settings': r.method == 'PUT'
                ? jsonDecode(r.body)['settings']
                : '{"sportTypes":["Run"]}',
          });
        }
        return null;
      },
    );
    await h.start();
    await pumpApp(
      tester,
      h,
      const Scaffold(body: StravaProofTile(habitId: 'h1')),
      platform: TargetPlatform.iOS,
    );
    expect(
      find.textContaining('Checks off when you record: Run'),
      findsOneWidget,
    );

    await tester.tap(find.text('Complete with Strava'));
    await settle(tester);
    // A new type gets a readable name and the plain sports icon.
    expect(find.text('Snow kite'), findsOneWidget);
    expect(find.byIcon(Icons.sports), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Snowboarding'));
    await settle(tester);
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(h.requests.where((r) => r.method == 'PUT'), isEmpty);

    await tester.tap(find.text('Complete with Strava'));
    await settle(tester);
    expect(find.text('1 selected'), findsOneWidget, reason: 'Cancel kept Run');
    await tester.tap(find.bySemanticsLabel('Run'));
    await settle(tester);
    final use = find.widgetWithText(GlassButton, 'Use Strava');
    expect(tester.widget<GlassButton>(use).onPressed, isNull);
    await tester.tap(find.bySemanticsLabel('Ride'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Snowboarding'));
    await settle(tester);
    await tester.tap(use);
    await settle(tester);
    final put = h.requests.singleWhere((r) => r.method == 'PUT');
    expect(
      jsonDecode(put.body)['settings'],
      '{"sportTypes":["Ride","Snowboard"]}',
    );
    expect(
      find.textContaining('Checks off when you record: Ride, Snowboarding'),
      findsOneWidget,
    );
    await finish(tester, h);
  });

  group('Add habit pill', () {
    ScrollPosition today(WidgetTester tester) => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    Finder add() => find.bySemanticsLabel(RegExp('^Add habit'));
    // What a screen reader can reach: the hidden pill leaves this tree.
    FinderBase<SemanticsNode> read() =>
        find.semantics.byLabel(RegExp('^Add habit'));
    Future<void> to(WidgetTester tester, double y) async {
      today(tester).jumpTo(y);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('hides after 20 down, comes back after 12 up or at the end', (
      tester,
    ) async {
      final h = SessionHarness(habits: longList());
      await pumpApp(tester, h, const AuthedGate(), platform: platforms.first);
      await to(tester, 15);
      expect(read(), findsOneWidget, reason: '15 down is not enough');
      await to(tester, 25);
      expect(read(), findsNothing, reason: 'hidden and not read out');
      await to(tester, 17);
      expect(read(), findsNothing, reason: '8 up is not enough');
      await to(tester, 12);
      expect(read(), findsOneWidget, reason: '13 up');
      await to(tester, 200);
      expect(read(), findsNothing);
      await to(tester, today(tester).maxScrollExtent);
      expect(read(), findsOneWidget, reason: 'at the end');
      await to(tester, 100);
      expect(read(), findsOneWidget, reason: 'scrolled up');
      await to(tester, 300);
      expect(read(), findsNothing);
      await to(tester, 0);
      expect(read(), findsOneWidget, reason: 'at the top');
      await finish(tester, h);
    });

    testWidgets('stays with a screen reader on', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final h = SessionHarness(habits: longList());
      await pumpApp(tester, h, const AuthedGate(), platform: platforms.first);
      await to(tester, 300);
      expect(read(), findsOneWidget);
      await finish(tester, h);
    });

    testWidgets('Undo sits 12 above it and the list makes room at the end', (
      tester,
    ) async {
      var done = false;
      final h = SessionHarness(
        respond: (r) async {
          if (r.url.path.endsWith('/overview')) {
            return jsonResponse({
              ...overviewBody(),
              'habits': longList(done15: done),
            });
          }
          if (r.url.path.endsWith('/v1/executions') && r.method == 'POST') {
            done = true;
          }
          return null;
        },
      );
      await pumpApp(tester, h, const AuthedGate(), platform: platforms.first);
      await to(tester, today(tester).maxScrollExtent);
      tester.semantics.tap(find.semantics.byLabel('Check in Habit 15'));
      // Not settle: the bar's 5 second countdown would run out.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final undo = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_UndoBar',
      );
      expect(undo, findsOneWidget);
      expect(
        tester.getRect(add()).top - tester.getRect(undo).bottom,
        moreOrLessEquals(12, epsilon: 0.5),
      );
      // Still at the end, with the last section above the bar.
      expect(
        tester.getRect(find.text('Vacation')).bottom,
        lessThan(tester.getRect(undo).top),
      );
      await finish(tester, h);
    });
  });

  // Save changes gets a 500; the reload decides whether it saved.
  for (final landed in [true, false]) {
    testWidgets(
      'a save that gets a 500 reloads: '
      '${landed ? 'it saved, so Edit closes as saved' : 'it did not, so the error card'}',
      (tester) async {
        Map<String, Object?> saved = habitVersion;
        final h = SessionHarness(
          respond: (r) async {
            if (!r.url.path.endsWith('/Habit/user-1/h1')) return null;
            if (r.method == 'PUT') {
              if (landed) {
                saved = {
                  ...habitVersion,
                  ...jsonDecode(r.body) as Map<String, Object?>,
                };
              }
              return http.Response('', 500);
            }
            return jsonResponse(saved);
          },
        );
        await h.start();
        Object? popped = 'not popped';
        await pumpApp(
          tester,
          h,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                popped = await Navigator.of(context).push<Object?>(
                  MaterialPageRoute(
                    builder: (_) => const HabitEditorView(habitId: 'h1'),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
          platform: TargetPlatform.iOS,
        );
        await tester.tap(find.text('Open'));
        await settle(tester);
        await tester.enterText(find.byType(TextField).first, 'Morning run');
        await settle(tester);
        await tester.tap(find.text('Save changes'));
        await settle(tester);

        expect(h.requests.where((r) => r.method == 'PUT'), hasLength(1));
        if (landed) {
          expect(find.byType(HabitEditorView), findsNothing);
          expect(popped, true);
          expect(find.byType(ErrorCard), findsNothing);
        } else {
          expect(find.byType(HabitEditorView), findsOneWidget);
          expect(find.byType(ErrorCard), findsOneWidget);
          expect(find.textContaining('save Morning run'), findsOneWidget);
        }
        await finish(tester, h);
      },
    );
  }
}
