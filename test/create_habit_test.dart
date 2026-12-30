import 'dart:convert';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/habit/create_habit_view.dart';
import 'package:alcohol_neon/features/habit/flow_widgets.dart';
import 'package:alcohol_neon/features/habit/habit_draft.dart';
import 'package:alcohol_neon/features/nfc/tag_scanner.dart';
import 'package:alcohol_neon/features/strava/activity_chooser.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

/// A scanner that answers from [scans] in turn, with no NFC hardware.
class FakeTags extends TagScanner {
  FakeTags(this.scans, {this.nfc = NfcState.on});
  final List<TagScan> scans;
  NfcState nfc;
  final overwrites = <bool>[];
  var settingsOpened = 0;

  @override
  Future<NfcState> state() async => nfc;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<TagScan> scan(SessionController session, {bool overwrite = false}) {
    overwrites.add(overwrite);
    return Future.value(scans.removeAt(0));
  }
}

/// Opens New habit from a page, so Close and Create can pop it.
Future<void> openCreate(
  WidgetTester tester,
  SessionHarness h, {
  TargetPlatform platform = TargetPlatform.iOS,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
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
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> tapLabel(WidgetTester tester, Pattern label) async {
  final f = find.bySemanticsLabel(label).last;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Names the habit and goes to step [step] (0-based) with Next.
Future<void> toStep(
  WidgetTester tester,
  int step, {
  String name = 'Walk',
}) async {
  await tester.enterText(find.byType(TextField).first, name);
  for (var i = 0; i < step; i++) {
    await tapText(tester, 'Next');
  }
}

/// The value line of the summary row titled [title].
Finder rowValue(String title, String value) => find.descendant(
  of: find.widgetWithText(SummaryRow, title),
  matching: find.text(value),
);

/// Taps Next [n] times from the current step.
Future<void> next(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tapText(tester, 'Next');
  }
}

Iterable<http.Request> calls(SessionHarness h, String method, String path) =>
    h.requests.where((r) => r.method == method && r.url.path.endsWith(path));

/// zinc that creates habit "h9" (version "v9"), with a saved card; [link]
/// answers the sticker link.
SessionHarness harness({int link = 200}) => SessionHarness(
  respond: (r) async {
    final p = r.url.path;
    if (r.method == 'POST' && p.endsWith('/Habit/user-1')) {
      return jsonResponse({...habitVersion, 'id': 'v9', 'habitId': 'h9'});
    }
    if (p.endsWith('/consent')) {
      return jsonResponse({'hasPaymentConsent': true});
    }
    if (r.method == 'PUT' && p.contains('/NfcTag/')) {
      return link == 200
          ? jsonResponse({'id': 'n1', 'habitId': 'h9', 'userId': 'user-1'})
          : jsonResponse({'title': 'Conflict', 'status': link}, link);
    }
    return null;
  },
);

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
    CreateHabitView.tags = FakeTags([], nfc: NfcState.none);
    CreateHabitView.askNotifications = () async => true;
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(timezoneChannel, null);
    CreateHabitView.clock = DateTime.now;
    CreateHabitView.tags = const TagScanner();
  });

  testWidgets('the name-only path creates a weekday habit with no stake, '
      'only from the review, then shows Habit created', (tester) async {
    final h = harness();
    await h.start();
    await openCreate(tester, h);
    expect(find.text('1 of 4 · Habit'), findsOneWidget);

    // An empty name stays on step 1 and says why beside the field.
    await tapText(tester, 'Next');
    expect(find.text('Give your habit a name.'), findsOneWidget);
    expect(find.text('1 of 4 · Habit'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  Walk for 10 minutes  ');
    for (final step in ['Schedule', 'Check-in', 'Stake']) {
      await tapText(tester, 'Next');
      expect(find.textContaining('· $step'), findsOneWidget);
    }
    expect(find.text('Tap Next to leave this out. No charge.'), findsOneWidget);
    await tapText(tester, 'Next');

    expect(find.text('Review your habit'), findsOneWidget);
    expect(find.text('No charge\nFriends: None'), findsOneWidget);
    // Wednesday is a weekday, so today counts, to Singapore's midnight.
    expect(find.textContaining('Today counts · Wed, Dec 16'), findsOneWidget);
    expect(find.textContaining('midnight in Singapore'), findsOneWidget);
    expect(calls(h, 'POST', '/Habit/user-1'), isEmpty);

    await tapText(tester, 'Create habit');
    final body =
        jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)
            as Map<String, Object?>;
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
    expect(find.text('Habit created'), findsOneWidget);
    expect(calls(h, 'PUT', ''), isEmpty, reason: 'no sticker, no link');

    // Today counts, so Check in works on the spot.
    await tapLabel(tester, 'Check in');
    expect(calls(h, 'POST', '/user-1/v9/executions'), hasLength(1));
    expect(find.text('✓ Checked in for today'), findsOneWidget);
    await tapText(tester, 'Done');
    expect(find.byType(CreateHabitView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('stakes off: the last step is Accountability, with friends '
      'only, and the habit still gets created', (tester) async {
    stakesOff();
    final h = harness();
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 3);
    expect(find.text('4 of 4 · Accountability'), findsOneWidget);
    expect(find.widgetWithText(SummaryRow, 'Charity'), findsNothing);
    expect(find.widgetWithText(SummaryRow, 'Friends'), findsOneWidget);
    expect(find.text('Tap Next to leave this out.'), findsOneWidget);
    await tapText(tester, 'Next');

    expect(find.text('Review your habit'), findsOneWidget);
    expect(find.text('Accountability'), findsOneWidget);
    expect(find.text('Friends: None'), findsOneWidget);
    expect(
      find.textContaining(RegExp('stake|charit|charge', caseSensitive: false)),
      findsNothing,
    );
    await tapText(tester, 'Create habit');
    final body =
        jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)
            as Map<String, Object?>;
    expect(body['stake'], '0');
    expect(body['charityId'], isNull);
    expect(find.text('Habit created'), findsOneWidget);
    await tapText(tester, 'Done');
    expect(find.byType(CreateHabitView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('the picture follows the name until one is picked, then a '
      'rename keeps it and Create saves it', (tester) async {
    final h = harness();
    await h.start();
    await openCreate(tester, h);
    final field = find.byType(TextField).first;

    // Neutral art and no caption while the name is empty. The picture is
    // its own 48+ button left of the field, centred on it.
    final button = find.bySemanticsLabel('Change picture, Sloth');
    expect(button, findsOneWidget);
    final art = tester.getRect(button);
    final box = tester.getRect(field);
    expect(art.width, greaterThanOrEqualTo(48));
    expect(art.height, greaterThanOrEqualTo(48));
    expect(art.right, lessThan(box.left));
    expect(art.center.dy, closeTo(box.center.dy, 1));
    expect(find.textContaining('Suggested'), findsNothing);
    await tester.enterText(field, 'Plan brunch');
    await tester.pump();
    expect(find.text('Using default picture'), findsOneWidget);
    await tester.enterText(field, 'Evening run');
    await tester.pump();
    expect(find.text('Suggested: Run'), findsOneWidget);
    expect(find.text('Use suggestion'), findsNothing);

    // Pick Gym in the grid: it closes and the choice sticks.
    await tapLabel(tester, 'Change picture, Run');
    expect(find.text('Habit picture'), findsOneWidget);
    expect(find.bySemanticsLabel('Run, selected'), findsOneWidget);
    await tapLabel(tester, 'Gym');
    expect(find.text('Habit picture'), findsNothing);
    expect(find.text('Chosen: Gym'), findsOneWidget);

    // A rename keeps the hand-picked picture.
    await tester.enterText(field, 'Read 10 pages');
    await tester.pump();
    expect(find.text('Chosen: Gym'), findsOneWidget);

    await next(tester, 4);
    expect(find.text('Review your habit'), findsOneWidget);
    await tapText(tester, 'Create habit');
    final body =
        jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)
            as Map<String, Object?>;
    expect(body['pictureKey'], 'gym');
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Use suggestion goes back to matching the name', (tester) async {
    final h = harness();
    await h.start();
    await openCreate(tester, h);
    await tester.enterText(find.byType(TextField).first, 'Walk the dog');
    await tester.pump();
    expect(find.text('Suggested: Dog walk'), findsOneWidget);
    await tapLabel(tester, 'Change picture, Dog walk');
    await tapLabel(tester, 'Sloth');
    expect(find.text('Chosen: Sloth'), findsOneWidget);
    // Use suggestion lives in the grid.
    expect(find.text('Use suggestion'), findsNothing);
    await tapLabel(tester, 'Change picture, Sloth');
    // Centre it: the edge of the screen sits under the Next bar.
    final use = find.text('Use suggestion');
    await Scrollable.ensureVisible(tester.element(use), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(use);
    await tester.pumpAndSettle();
    expect(find.text('Suggested: Dog walk'), findsOneWidget);
    await next(tester, 4);
    await tapText(tester, 'Create habit');
    final body =
        jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)
            as Map<String, Object?>;
    expect(body['pictureKey'], 'dog');
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('a step opened from the review returns straight to it, '
      'keeping the last valid name', (tester) async {
    final h = harness();
    await h.start();
    await openCreate(tester, h, platform: TargetPlatform.android);
    await toStep(tester, 4, name: 'Read 10 pages');
    await tapLabel(tester, RegExp('^Edit Habit'));
    expect(find.text('Back to review'), findsOneWidget);

    // An emptied name is incomplete: Back keeps the old one.
    await tester.enterText(find.byType(TextField), '');
    await tapLabel(tester, 'Back');
    expect(find.text('Review your habit'), findsOneWidget);
    expect(find.text('Read 10 pages'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Close leaves an untouched flow, and asks on the page once '
      'something changed', (tester) async {
    final h = harness();
    await h.start();
    await openCreate(tester, h);
    await tapLabel(tester, 'Close');
    expect(find.byType(CreateHabitView), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Drink water');
    await tapLabel(tester, 'Close');
    expect(find.text('Discard this habit?'), findsOneWidget);
    expect(find.text('Your answers will be lost.'), findsOneWidget);
    // The draft stays in view under the panel, but nothing behind it takes
    // a tap or a screen reader.
    expect(find.text('What do you want to do?'), findsOneWidget);
    expect(find.semantics.byLabel('Close'), findsNothing);
    final back = find.byWidgetPredicate(
      (w) =>
          w is Icon &&
          (w.icon == Icons.arrow_back_rounded ||
              w.icon == Icons.chevron_left_rounded),
    );
    await tester.tap(back, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Discard this habit?'), findsOneWidget);
    // Keep editing comes first, then the red Discard.
    expect(
      tester.getCenter(find.text('Keep editing')).dy,
      lessThan(tester.getCenter(find.text('Discard')).dy),
    );
    // Back closes the panel, not the flow.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this habit?'), findsNothing);
    await tapLabel(tester, 'Close');
    await tapLabel(tester, 'Keep editing');
    expect(find.text('Discard this habit?'), findsNothing);
    expect(find.text('What do you want to do?'), findsOneWidget);
    // Android Back on step 1 asks too.
    await tapLabel(tester, 'Back');
    expect(find.text('Discard this habit?'), findsOneWidget);
    await tapLabel(tester, 'Discard');
    expect(find.byType(CreateHabitView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('money: the last charity used is filled in, the list puts it '
      'first, US\$0.01 to US\$10,000 with 2 decimals, and the stake reaches '
      'Create', (tester) async {
    final base = harness();
    final h = SessionHarness(
      respond: (r) async => r.url.path.endsWith('/Charity')
          ? jsonResponse([
              {
                'id': 'c2',
                'name': 'Zoo Fund',
                'countries': ['SG'],
              },
              {
                'id': 'ch1',
                'name': 'Red Cross',
                'countries': ['US', 'GB'],
              },
              {
                'id': 'c3',
                'name': 'animal aid',
                'countries': ['XX'],
              },
            ])
          : base.respond!(r),
    );
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 3);
    expect(rowValue('Charity', 'None'), findsOneWidget);
    await tapText(tester, 'Charity');
    // The saved default, the last charity used, is filled in.
    expect(find.text('Red Cross'), findsOneWidget);
    expect(find.text('Last one you used'), findsOneWidget);
    // Nothing set up yet, so nothing to remove.
    expect(find.text('Remove charity'), findsNothing);
    // No money until an amount is picked.
    await tapText(tester, 'Done');
    expect(find.text('Donation per miss in US dollars'), findsOneWidget);
    await tapText(tester, 'Change charity');
    // The saved charity first, the rest by name, countries by name.
    final ys = [
      for (final n in ['Red Cross', 'animal aid', 'Zoo Fund'])
        tester.getCenter(find.text(n)).dy,
    ];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(find.text('United States, United Kingdom'), findsOneWidget);
    expect(find.text('XX'), findsOneWidget);
    expect(
      calls(h, 'GET', '/Charity').first.url.queryParameters['Limit'],
      '51',
    );
    await tapText(tester, 'Red Cross');
    final amount = find.bySemanticsLabel(RegExp('^Amount in US dollars'));
    expect(amount, findsOneWidget);

    // A charity with no amount can't be done.
    await tapText(tester, 'Done');
    expect(find.text('Donation per miss in US dollars'), findsOneWidget);

    final field = find.byType(TextField).last;
    await tester.enterText(field, '10000.5');
    await tester.pump();
    expect(find.text('US\$10,000.50'), findsNothing);
    await tester.enterText(field, '10001');
    await tester.pump();
    expect(
      find.text('Use up to US\$10,000 and 2 decimal places.'),
      findsOneWidget,
    );
    await tester.enterText(field, '7.255');
    await tester.pump();
    expect(
      find.text('Use up to US\$10,000 and 2 decimal places.'),
      findsOneWidget,
    );
    await tester.enterText(field, '7.25');
    await tester.pump();
    await tapText(tester, 'Done');
    expect(find.text('Red Cross, US\$7.25'), findsOneWidget);
    await tapText(tester, 'Next');
    expect(
      find.text('US\$7.25 to Red Cross per miss\nFriends: None'),
      findsOneWidget,
    );
    // Money and today counts: the time left to midnight, 14 h.
    expect(find.text('14 h 0 min left to check in today.'), findsOneWidget);

    await tapText(tester, 'Create habit');
    final body =
        jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)
            as Map<String, Object?>;
    expect(body['stake'], '7.25');
    expect(body['charityId'], 'ch1');
    // Already the default: nothing to update.
    expect(calls(h, 'PUT', '/Configuration/cfg1'), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  group('NFC', () {
    testWidgets('a blank sticker is set up on the step and linked at '
        'Create', (tester) async {
      final tags = FakeTags([
        const TagScan(TagScanKind.found, tagId: 'tag-new', written: true),
      ]);
      CreateHabitView.tags = tags;
      final h = harness();
      await h.start();
      await openCreate(tester, h);
      await toStep(tester, 2);
      expect(find.text('Not set up'), findsOneWidget);
      await tapText(tester, 'NFC tag');
      expect(
        find.text(
          'Blank stickers are set up permanently. This can’t be undone.',
        ),
        findsOneWidget,
      );
      expect(find.text('Remove tag'), findsNothing);
      await tapText(tester, 'Scan tag');
      expect(find.text('Sticker set up'), findsOneWidget);
      expect(tags.overwrites, [false]);
      await tapText(tester, 'Done');
      expect(find.text('Sticker ready'), findsOneWidget);
      expect(calls(h, 'PUT', ''), isEmpty, reason: 'no link before Create');

      // Discarding now leaves the sticker set up, and says so.
      await tapLabel(tester, 'Close');
      expect(
        find.text(
          'Your answers will be lost. Your sticker stays set up. You can '
          'link it to another habit later.',
        ),
        findsOneWidget,
      );
      await tapLabel(tester, 'Keep editing');

      // Set up now, so the panel offers Remove; Cancel keeps the sticker.
      await tapText(tester, 'NFC tag');
      expect(find.text('Remove tag'), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(find.text('Sticker ready'), findsOneWidget);

      await next(tester, 2);
      expect(find.text('NFC tag'), findsOneWidget);
      await tapText(tester, 'Create habit');
      final put = calls(h, 'PUT', '/NfcTag/user-1/tag-new').single;
      expect(jsonDecode(put.body), {'habitId': 'h9'});
      expect(find.text('✓ Tag linked'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('another account\'s sticker: the habit is still made, says '
        'so, and check in by hand still works', (tester) async {
      CreateHabitView.tags = FakeTags([
        const TagScan(TagScanKind.found, tagId: 'tag-theirs'),
      ]);
      final h = harness(link: 409);
      await h.start();
      await openCreate(tester, h);
      await toStep(tester, 2);
      await tapText(tester, 'NFC tag');
      await tapText(tester, 'Scan tag');
      await tapText(tester, 'Done');
      await next(tester, 2);
      await tapText(tester, 'Create habit');

      expect(calls(h, 'POST', '/Habit/user-1'), hasLength(1));
      expect(
        find.textContaining('This sticker belongs to another account.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Use another sticker'), findsOneWidget);
      await tapLabel(tester, 'Check in');
      expect(calls(h, 'POST', '/user-1/v9/executions'), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('a sticker on another habit moves here; other data asks, '
        'then erases on a second scan', (tester) async {
      final tags = FakeTags([
        const TagScan(TagScanKind.data),
        const TagScan(TagScanKind.used, tagId: 'tag-read', usedBy: 'Read'),
      ]);
      CreateHabitView.tags = tags;
      final h = harness();
      await h.start();
      await openCreate(tester, h);
      await toStep(tester, 2);
      await tapText(tester, 'NFC tag');
      await tapText(tester, 'Scan tag');
      expect(find.textContaining('This sticker has other data.'), findsOne);
      await tapLabel(tester, 'Erase and scan again');
      expect(tags.overwrites, [false, true]);

      expect(find.textContaining('This sticker checks in “Read”.'), findsOne);
      await tapLabel(tester, 'Move here');
      expect(
        find.text('It moves from “Read” when you create this habit.'),
        findsOneWidget,
      );
      await tapText(tester, 'Done');
      expect(find.text('Sticker ready · Moves from “Read”'), findsOneWidget);
      await next(tester, 2);
      await tapText(tester, 'Create habit');
      expect(calls(h, 'PUT', '/NfcTag/user-1/tag-read'), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });

    testWidgets('no reader hides the section; NFC off offers its settings', (
      tester,
    ) async {
      final h = harness();
      await h.start();
      await openCreate(tester, h, platform: TargetPlatform.android);
      await toStep(tester, 2);
      expect(find.text('NFC tag'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());

      final tags = FakeTags([], nfc: NfcState.off);
      CreateHabitView.tags = tags;
      await openCreate(tester, h, platform: TargetPlatform.android);
      await toStep(tester, 2);
      expect(find.text('NFC is off'), findsOneWidget);
      await tapText(tester, 'NFC tag');
      expect(
        find.text('NFC is off. Turn it on in Settings to scan.'),
        findsOneWidget,
      );
      await tapLabel(tester, 'Open NFC settings');
      expect(tags.settingsOpened, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  });

  testWidgets('at the habit limit, Create shows the limit sheet and keeps '
      'the draft', (tester) async {
    final h = SessionHarness(
      habits: [
        overviewHabit('a', 'One', status: 'pending'),
        overviewHabit('b', 'Two', status: 'pending'),
      ],
      respond: (r) async {
        if (r.url.path.endsWith('/Subscription/user-1')) {
          return jsonResponse({'tier': 'free', 'cancelAtPeriodEnd': false});
        }
        if (r.url.path.endsWith('/Subscription/plans')) {
          return jsonResponse([
            {
              'key': 'free',
              'priceCents': 0,
              'habitsMax': 2,
              'habitsUnlimited': false,
              'skipsMonthly': 2,
              'vacationWindowsYearly': 1,
              'freezeBase': 0,
            },
          ]);
        }
        return null;
      },
    );
    await h.start();
    await openCreate(tester, h);
    // Nothing stops the person before they have written the habit.
    expect(find.text('What do you want to do?'), findsOneWidget);
    expect(find.text('You have 2 habits'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Walk');
    for (var i = 0; i < 4; i++) {
      await tapText(tester, 'Next');
    }
    await tester.tap(find.text('Create habit'));
    // The sheet asks zinc what this phone may buy; the storefront lookup
    // gives up after 2 seconds in tests.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
    expect(find.text('You have 2 habits'), findsOneWidget);
    expect(find.text('That is the most on Free.'), findsOneWidget);
    expect(
      find.text('Your new habit is saved. Come back to it any time.'),
      findsOneWidget,
    );
    expect(calls(h, 'POST', '/Habit/user-1'), isEmpty);

    // The CTA for this phone never loaded, so the sheet only says OK.
    await tapText(tester, 'OK');
    expect(find.text('Review your habit'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('a lead reminder follows the habit time, a fixed one becomes '
      'a lead when the gap fits, and the phone\'s 24-hour clock shows', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final h = harness();
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 1);
    expect(rowValue('Habit time', 'Anytime'), findsOneWidget);
    expect(rowValue('Reminder time', 'Off'), findsOneWidget);

    Future<void> wheel(String label, int by) async {
      for (var i = 0; i < by.abs(); i++) {
        final f = find.semantics.byLabel(label);
        by > 0 ? tester.semantics.increase(f) : tester.semantics.decrease(f);
        await tester.pumpAndSettle();
      }
    }

    // Anytime: only a fixed reminder, here 6:00 AM.
    await tapText(tester, 'Reminder time');
    await tapText(tester, 'Remind me');
    expect(
      find.text('Anytime has no start time. Pick a fixed reminder.'),
      findsOneWidget,
    );
    await wheel('Hour', -1);
    await tapText(tester, 'Done');
    expect(rowValue('Reminder time', 'Fixed · 6:00 AM'), findsOneWidget);

    // A 7:00 habit sits exactly 60 min after it: it becomes a lead.
    await tapText(tester, 'Habit time');
    await tapText(tester, 'Done');
    expect(rowValue('Habit time', '7:00 AM'), findsOneWidget);
    expect(
      find.text('Reminder now follows your habit: 60 min before · 6:00 AM'),
      findsOneWidget,
    );

    // The lead follows the habit to 8:00, then a shorter lead.
    await tapText(tester, 'Habit time');
    await wheel('Hour', 1);
    await tapText(tester, 'Done');
    expect(rowValue('Reminder time', '60 min before · 7:00 AM'), findsOne);
    await tapText(tester, 'Reminder time');
    await wheel('Minutes before', -2);
    expect(find.text('Reminder at 7:45 AM'), findsOneWidget);
    await tapText(tester, 'Done');
    expect(rowValue('Reminder time', '15 min before · 7:45 AM'), findsOne);

    // Cancel changes nothing.
    await tapText(tester, 'Habit time');
    await wheel('Hour', 2);
    await tapText(tester, 'Cancel');
    expect(rowValue('Habit time', '8:00 AM'), findsOneWidget);

    // Anytime turns the lead off, saying why.
    await tapText(tester, 'Habit time');
    expect(find.text('Anytime turns off the lead reminder.'), findsOneWidget);
    await tapText(tester, 'Anytime');
    expect(rowValue('Reminder time', 'Off'), findsOneWidget);
    expect(find.text('Reminder off. You can set a fixed time.'), findsOne);
    await tester.pumpWidget(const SizedBox.shrink());

    tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
    addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
    await openCreate(tester, h);
    await toStep(tester, 1);
    await tapText(tester, 'Habit time');
    expect(find.semantics.byLabel('AM or PM'), findsNothing);
    await tapText(tester, 'Done');
    expect(rowValue('Habit time', '07:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
    semantics.dispose();
  });

  testWidgets('the days sit 4 + 3 and every target is at least 44pt on a '
      '320pt phone', (tester) async {
    final h = harness();
    await h.start();
    await openCreate(tester, h, size: const Size(320, 640));
    await toStep(tester, 1);
    for (final day in weekDays) {
      final r = tester.getRect(find.bySemanticsLabel(day.$1));
      expect(r.width, greaterThanOrEqualTo(44), reason: day.$1);
      expect(r.height, greaterThanOrEqualTo(48), reason: day.$1);
    }
    // 2 rows, Mon to Thu then Fri to Sun, in the same 4 columns.
    Rect at(int i) => tester.getRect(find.bySemanticsLabel(weekDays[i].$1));
    for (final i in [1, 2, 3]) {
      expect(at(i).top, at(0).top);
      expect(at(i).left, greaterThan(at(i - 1).right));
    }
    expect(at(4).top, greaterThan(at(0).bottom));
    for (final i in [5, 6]) {
      expect(at(i).top, at(4).top);
    }
    for (final i in [4, 5, 6]) {
      expect(at(i).left, at(i - 4).left);
      expect(at(i).width, at(i - 4).width);
    }
    expect(tester.takeException(), isNull);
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

    test('time left counts up to midnight', () {
      expect(
        leftToday(DateTime(2026, 12, 16, 23, 50)),
        '10 min left to check in today.',
      );
      expect(
        leftToday(DateTime(2026, 12, 16, 22, 59, 30)),
        '1 h 1 min left to check in today.',
      );
    });

    test('typed dollars become cents, up to 2 decimals', () {
      expect(centsOf('5'), 500);
      expect(centsOf('0.01'), 1);
      expect(centsOf('10.5'), 1050);
      expect(centsOf('10000'), maxStakeCents);
      expect(centsOf('1.234'), isNull);
      expect(centsOf('123456'), isNull);
      expect(cash(maxStakeCents), 'US\$10,000.00');
    });
  });

  testWidgets('Check-in lists Strava activities on the step: search keeps '
      'hidden picks, Done folds them and Create binds them', (tester) async {
    final h = stravaHarness(['Yoga', 'Run', 'TrailRun', 'VirtualRun', 'Golf']);
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 2);
    expect(find.text('Connected · No activities'), findsOneWidget);
    await tapText(tester, 'Strava');
    expect(find.text('Remove Strava'), findsNothing);
    expect(find.text('0 selected'), findsOneWidget);
    // Popular first, then by name.
    final names = ['Run', 'Trail run', 'Yoga', 'Golf', 'Virtual run'];
    final ys = [for (final n in names) tester.getCenter(find.text(n)).dy];
    expect(ys, orderedEquals([...ys]..sort()));

    await tapLabel(tester, 'Golf');
    final search = find.widgetWithText(TextField, 'Search activities');
    await tester.enterText(search, 'run');
    await tester.pump();
    // The row behind the panel already says Golf; the list hides it.
    expect(
      find.descendant(
        of: find.byType(ActivityChooser),
        matching: find.text('Golf'),
      ),
      findsNothing,
    );
    expect(find.text('Virtual run'), findsOneWidget);
    await tapLabel(tester, 'Trail run');
    expect(find.text('2 selected'), findsOneWidget);

    await tester.enterText(search, 'chess');
    await tester.pump();
    expect(find.text('No activities match “chess”.'), findsOneWidget);
    await tapText(tester, 'Clear search');
    expect(find.text('Golf'), findsOneWidget);

    // The count shows only the picks.
    await tapText(tester, '2 selected');
    expect(find.text('Run'), findsNothing);
    expect(find.text('Golf'), findsOneWidget);
    await tapText(tester, 'All activities');

    await tapText(tester, 'Done · 2 selected');
    expect(find.text('Trail run, Golf'), findsOneWidget);

    // Cancel puts the picks back; Remove says the account stays.
    await tapText(tester, 'Strava');
    await tapLabel(tester, 'Golf');
    await tapText(tester, 'Cancel');
    expect(find.text('Trail run, Golf'), findsOneWidget);
    await tapText(tester, 'Strava');
    expect(
      find.textContaining('Removing Strava keeps your account connected.'),
      findsOneWidget,
    );
    expect(find.text('Remove Strava'), findsOneWidget);
    await tapText(tester, 'Cancel');

    await next(tester, 2);
    await tapText(tester, 'Create habit');
    final bind = calls(h, 'PUT', '/Proof/user-1/h9').single;
    expect(
      jsonDecode(bind.body)['settings'],
      '{"sportTypes":["TrailRun","Golf"]}',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Friends: the picker sums up on Stake and Review, Cancel and '
      'Remove change only friends, and Create saves them', (tester) async {
    final base = harness();
    final h = SessionHarness(
      respond: (r) async {
        final p = r.url.path;
        if (p.endsWith('/Friend/user-1')) {
          return jsonResponse([
            {'userId': 'u-mei', 'username': 'mei'},
            {'userId': 'u-sam', 'username': 'sam'},
          ]);
        }
        if (r.method == 'PUT' && p.contains('/FriendStake/')) {
          return jsonResponse({'habitId': 'h9', 'friends': []});
        }
        return base.respond!(r);
      },
    );
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 3);
    expect(rowValue('Friends', 'None'), findsOneWidget);
    await tapText(tester, 'Friends');
    expect(find.text('Remove friends from habit'), findsNothing);
    await tapText(tester, 'sam');
    await tapText(tester, 'mei');
    await tapText(tester, 'Done');
    // In pick order.
    expect(rowValue('Friends', 'Tell sam and 1 more'), findsOneWidget);
    expect(find.text('Tap Next to leave this out. No charge.'), findsNothing);

    // Cancel keeps both; Remove clears friends only.
    await tapText(tester, 'Friends');
    await tapText(tester, 'mei');
    await tapText(tester, 'Cancel');
    expect(rowValue('Friends', 'Tell sam and 1 more'), findsOneWidget);
    await tapText(tester, 'Friends');
    await tapText(tester, 'Remove friends from habit');
    expect(rowValue('Friends', 'None'), findsOneWidget);
    expect(rowValue('Charity', 'None'), findsOneWidget);

    await tapText(tester, 'Friends');
    await tapText(tester, 'mei');
    await tapText(tester, 'Done');
    await next(tester, 1);
    expect(find.text('No charge\nTell mei'), findsOneWidget);
    await tapText(tester, 'Create habit');
    final put = calls(h, 'PUT', '/FriendStake/user-1/h9').single;
    expect(jsonDecode(put.body), {
      'friendUserIds': ['u-mei'],
    });
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('no charity used yet: Charity opens the list, as before, and '
      'the one picked becomes the default', (tester) async {
    final base = harness();
    final h = SessionHarness(
      respond: (r) async {
        final p = r.url.path;
        if (p.endsWith('/Configuration/me')) {
          return jsonResponse({
            'principal': {
              'id': 'cfg1',
              'timezone': 'Asia/Singapore',
              'defaultCharityId': null,
            },
            'charity': null,
          });
        }
        if (r.method == 'PUT' && p.endsWith('/Configuration/cfg1')) {
          return jsonResponse({'id': 'cfg1', ...jsonDecode(r.body) as Map});
        }
        if (p.endsWith('/Charity')) {
          return jsonResponse([
            {'id': 'ch1', 'name': 'Red Cross'},
            {'id': 'ch2', 'name': 'Furkids'},
          ]);
        }
        return base.respond!(r);
      },
    );
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 3);
    await tapText(tester, 'Charity');
    expect(find.text('Find a charity'), findsOneWidget);
    expect(find.text('Last one you used'), findsNothing);
    await tapText(tester, 'Furkids');
    expect(find.text('Last one you used'), findsNothing);
    await tapText(tester, '\$5');
    await tapText(tester, 'Done');
    await next(tester, 1);
    await tapText(tester, 'Create habit');
    expect(
      jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)['charityId'],
      'ch2',
    );
    expect(jsonDecode(calls(h, 'PUT', '/Configuration/cfg1').single.body), {
      'timezone': 'Asia/Singapore',
      'defaultCharityId': 'ch2',
    });
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Charity: Cancel puts back what the panel opened with, and '
      'Remove clears the stake', (tester) async {
    final base = harness();
    final h = SessionHarness(
      respond: (r) async => r.url.path.endsWith('/Charity')
          ? jsonResponse([
              {'id': 'ch1', 'name': 'Red Cross'},
              {'id': 'ch2', 'name': 'Furkids'},
            ])
          : r.method == 'PUT' && r.url.path.endsWith('/Configuration/cfg1')
          ? jsonResponse({'id': 'cfg1', ...jsonDecode(r.body) as Map})
          : base.respond!(r),
    );
    await h.start();
    await openCreate(tester, h);
    await toStep(tester, 3);
    // The last charity used is filled in; Cancel takes it back out.
    await tapText(tester, 'Charity');
    expect(find.text('Last one you used'), findsOneWidget);
    await tapText(tester, 'Cancel');
    expect(find.text('Find a charity'), findsNothing);
    expect(rowValue('Charity', 'None'), findsOneWidget);

    await tapText(tester, 'Charity');
    await tapText(tester, 'Change charity');
    await tapText(tester, 'Furkids');
    expect(find.text('Last one you used'), findsNothing);
    await tapText(tester, '\$5');
    await tapText(tester, 'Done');
    expect(find.text('Furkids, US\$5'), findsOneWidget);

    // A new charity and amount, then Cancel: back to Furkids, \$5.
    await tapText(tester, 'Charity');
    await tapText(tester, 'Change charity');
    await tapText(tester, 'Red Cross');
    await tapText(tester, '\$20');
    await tapText(tester, 'Cancel');
    expect(find.text('Furkids, US\$5'), findsOneWidget);

    // Remove clears it, and Cancel after a Remove isn't possible.
    await tapText(tester, 'Charity');
    await tapText(tester, 'Remove charity');
    expect(rowValue('Charity', 'None'), findsOneWidget);
    await tapText(tester, 'Charity');
    await tapText(tester, 'Change charity');
    await tapText(tester, 'Furkids');
    await tapText(tester, '\$5');
    await tapText(tester, 'Done');
    await next(tester, 1);
    await tapText(tester, 'Create habit');
    final body =
        jsonDecode(calls(h, 'POST', '/Habit/user-1').single.body)
            as Map<String, Object?>;
    expect(body['charityId'], 'ch2');
    expect(body['stake'], '5.00');
    // Furkids is now the last one used, so it becomes the default.
    expect(jsonDecode(calls(h, 'PUT', '/Configuration/cfg1').single.body), {
      'timezone': 'Asia/Singapore',
      'defaultCharityId': 'ch2',
    });
    expect(h.session.config?.defaultCharityId, 'ch2');
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });
}

/// zinc with Strava connected and its manifest allowing [types].
SessionHarness stravaHarness(List<String> types) {
  final base = harness();
  return SessionHarness(
    respond: (r) async {
      final p = r.url.path;
      if (p.endsWith('/Proof/plugins')) {
        return jsonResponse([
          {
            'key': 'strava',
            'name': 'Strava',
            'version': 1,
            'alwaysBound': false,
            'settingsSchema': jsonEncode({
              'properties': {
                'sportTypes': {
                  'items': {'enum': types},
                },
              },
            }),
          },
        ]);
      }
      if (p.endsWith('/Strava/user-1')) {
        return jsonResponse({'connected': true});
      }
      if (r.method == 'PUT' && p.contains('/Proof/')) {
        return jsonResponse({'pluginKey': 'strava'});
      }
      return base.respond!(r);
    },
  );
}
