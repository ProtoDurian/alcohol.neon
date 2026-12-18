import 'dart:convert';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/habit/create_habit_view.dart';
import 'package:alcohol_neon/features/habit/habit_draft.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

/// Opens New habit from a page, so Close and Create can pop it.
Future<void> openCreate(
  WidgetTester tester,
  SessionHarness h, {
  TargetPlatform platform = TargetPlatform.iOS,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionController>.value(value: h.session),
        ChangeNotifierProvider<AuthService>.value(value: h.auth),
      ],
      child: MaterialApp(
        theme: AppTheme.light.copyWith(platform: platform),
        navigatorObservers: [routeObserver],
        home: Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<bool>(
                  builder: (_) => const CreateHabitView(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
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
    // Wednesday 16 Dec 2026, 10:00 in Singapore (02:00 UTC).
    CreateHabitView.clock = () => DateTime.utc(2026, 12, 16, 2);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(timezoneChannel, null);
    CreateHabitView.clock = DateTime.now;
  });

  testWidgets('the default path creates a weekday habit with no stake, '
      'only from the review', (tester) async {
    final h = SessionHarness(
      respond: (r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/Habit/user-1')) {
          return jsonResponse({...habitVersion, 'habitId': 'h9'});
        }
        return null;
      },
    );
    await h.start();
    await openCreate(tester, h);
    expect(find.text('1 of 4 · Habit'), findsOneWidget);

    // An empty name stays on step 1 and says why.
    await tapText(tester, 'Continue');
    expect(find.text('Give your habit a name.'), findsOneWidget);
    expect(find.text('1 of 4 · Habit'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  Walk for 10 minutes  ');
    await tapText(tester, 'Continue');
    expect(find.text('2 of 4 · Time'), findsOneWidget);
    expect(find.text('Weekdays'), findsOneWidget);
    await tapText(tester, 'Continue');
    expect(find.text('3 of 4 · Proof'), findsOneWidget);
    await tapText(tester, 'Continue');
    expect(find.text('4 of 4 · Stake'), findsOneWidget);
    await tapText(tester, 'Review habit');

    expect(find.text('Review your habit'), findsOneWidget);
    expect(find.text('No stake'), findsOneWidget);
    // Wednesday is a weekday, so today counts.
    expect(find.textContaining('Starts today, Wed 16 Dec'), findsOneWidget);
    expect(
      h.requests.where(
        (r) => r.method == 'POST' && r.url.path.contains('/Habit/'),
      ),
      isEmpty,
    );

    await tapText(tester, 'Create habit');
    final post = h.requests.singleWhere(
      (r) => r.method == 'POST' && r.url.path.endsWith('/Habit/user-1'),
    );
    final body = jsonDecode(post.body) as Map<String, Object?>;
    expect(body['task'], 'Walk for 10 minutes');
    expect(body['daysOfWeek'], [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
    ]);
    expect(body['stake'], '0');
    expect(body['charityId'], isNull);
    expect(body['timezone'], 'Asia/Singapore');
    expect(find.byType(CreateHabitView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('a step opened from the review returns straight to it, '
      'keeping the last valid name', (tester) async {
    final h = SessionHarness();
    await h.start();
    await openCreate(tester, h, platform: TargetPlatform.android);
    await tester.enterText(find.byType(TextField), 'Read 10 pages');
    for (final label in ['Continue', 'Continue', 'Continue', 'Review habit']) {
      await tapText(tester, label);
    }
    await tester.tap(find.bySemanticsLabel(RegExp('^Change habit')));
    await tester.pumpAndSettle();
    expect(find.text('Back to review'), findsOneWidget);

    // An emptied name is incomplete: Back keeps the old one.
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Review your habit'), findsOneWidget);
    expect(find.text('Read 10 pages'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Close leaves an untouched flow, and asks once something '
      'changed', (tester) async {
    final h = SessionHarness();
    await h.start();
    await openCreate(tester, h);
    await tapText(tester, 'Close');
    expect(find.byType(CreateHabitView), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Drink water');
    await tapText(tester, 'Close');
    expect(find.text('Discard this habit?'), findsOneWidget);
    await tapText(tester, 'Keep editing');
    expect(find.byType(CreateHabitView), findsOneWidget);
    await tapText(tester, 'Close');
    await tapText(tester, 'Discard');
    expect(find.byType(CreateHabitView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Give to charity opens the amount at once; the pad stops at '
      'US\$10,000', (tester) async {
    final h = SessionHarness();
    await h.start();
    await openCreate(tester, h);
    await tester.enterText(find.byType(TextField), 'Walk');
    for (final label in ['Continue', 'Continue', 'Continue']) {
      await tapText(tester, label);
    }
    await tapText(tester, 'Give to charity');
    expect(find.text('Amount per missed day'), findsOneWidget);
    expect(find.text('US\$ —'), findsOneWidget);
    for (final k in '1000000'.split('')) {
      await tester.tap(find.bySemanticsLabel(k).last);
      await tester.pump();
    }
    expect(find.text('US\$10,000'), findsOneWidget);
    // One more digit would pass the cap, so nothing changes.
    await tester.tap(find.bySemanticsLabel('5').last);
    await tester.pump();
    expect(find.text('US\$10,000'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  group('draft', () {
    test('reminder offsets never fall before midnight and follow the habit '
        'time', () {
      expect(offsetsFor(const TimeOfDay(hour: 0, minute: 20)), [0, 5, 15]);
      final d = HabitDraft()..habitTime = const TimeOfDay(hour: 8, minute: 0);
      d.setReminderOffset(15);
      expect(d.reminder, const TimeOfDay(hour: 7, minute: 45));
      expect(d.setHabitTime(const TimeOfDay(hour: 9, minute: 30)), isNull);
      expect(d.reminder, const TimeOfDay(hour: 9, minute: 15));
      // 15 minutes before 00:10 would be yesterday: cleared, with a reason.
      expect(d.setHabitTime(const TimeOfDay(hour: 0, minute: 10)), isNotNull);
      expect(d.reminder, isNull);
    });

    test('a custom reminder stays fixed when the habit time moves', () {
      final d = HabitDraft()
        ..setCustomReminder(const TimeOfDay(hour: 6, minute: 0));
      d.setHabitTime(const TimeOfDay(hour: 20, minute: 0));
      expect(d.reminder, const TimeOfDay(hour: 6, minute: 0));
    });

    test('the first day skips to the next scheduled day', () {
      final d = HabitDraft()..days = {'Saturday', 'Sunday'};
      // Wednesday 16 Dec 2026 → Saturday 19 Dec.
      expect(d.firstDay(DateTime(2026, 12, 16, 23)), DateTime(2026, 12, 19));
    });

    test('time left counts to midnight', () {
      expect(
        todayCountsLine(DateTime(2026, 12, 16, 23, 50)),
        'Today counts. 10 minutes left to check in.',
      );
      expect(
        todayCountsLine(DateTime(2026, 12, 16, 22, 59)),
        'Today counts. 1 hour 1 minute left to check in.',
      );
    });

    test('amounts read as US dollars', () {
      expect(usd(500), 'US\$5');
      expect(usd(1050), 'US\$10.50');
      expect(usd(maxStakeCents), 'US\$10,000');
    });
  });
}
