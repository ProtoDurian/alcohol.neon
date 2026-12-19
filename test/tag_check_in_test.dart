// Option J on Today: a tag habit has one row and one tick. The tick opens a
// sheet that scans in place or checks in without the tag; with NFC off or
// no reader it offers only the hand check-in.
import 'dart:async';

import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/dashboard/tag_check_in_sheet.dart';
import 'package:alcohol_neon/features/nfc/nfc_service.dart';
import 'package:alcohol_neon/features/nfc/tag_scanner.dart';
import 'package:alcohol_neon/features/nfc/tap_complete_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'mobile_review_fixes_test.dart' show pumpScreen;
import 'support/session_harness.dart';

class FakeReader extends TagReader {
  FakeReader(this.nfc, {this.ios = false});
  final NfcState nfc;
  final bool ios;
  final scans = <Completer<Result<NfcScanResult>>>[];
  var cancels = 0;

  @override
  Future<NfcState> state() async => nfc;
  @override
  Future<Result<NfcScanResult>> scan() {
    scans.add(Completer());
    return scans.last.future;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    final last = scans.lastOrNull;
    if (last != null && !last.isCompleted) {
      last.complete(Err(Problem.local('Scan cancelled', type: 'neon:nfc')));
    }
  }

  @override
  bool get needsStart => ios;
}

SessionHarness tagHabit() => SessionHarness(
  respond: (r) async {
    if (!r.url.path.endsWith('/overview')) return null;
    final body = overviewBody();
    ((body['habits'] as List).single as Map)['proof'] = 'nfc';
    return jsonResponse(body);
  },
);

Iterable<Object> posts(SessionHarness h) => h.requests.where(
  (r) => r.method == 'POST' && r.url.path.contains('/executions'),
);

Future<void> openSheet(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Choose check-in for Read a chapter'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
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
    messenger.setMockMethodCallHandler(
      timezoneChannel,
      (_) async => 'America/New_York',
    );
  });
  tearDown(() {
    TagCheckInSheet.reader = const TagReader();
    messenger.setMockMethodCallHandler(timezoneChannel, null);
  });

  testWidgets('a tag habit has one 48 tick and no second row', (tester) async {
    final h = tagHabit();
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    expect(find.text('Scan tag'), findsNothing);
    expect(find.text('Check in'), findsNothing);
    final tick = find.bySemanticsLabel('Choose check-in for Read a chapter');
    expect(tick, findsOneWidget);
    expect(tester.getSize(tick).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(tick).height, greaterThanOrEqualTo(48));
    expect(find.textContaining('Tag', findRichText: true), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Android scans in the sheet at once; a read tag opens the tag '
      'result and nothing is checked in by hand', (tester) async {
    final reader = TagCheckInSheet.reader = FakeReader(NfcState.on);
    final h = tagHabit();
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    await openSheet(tester);
    expect(find.text('Hold your phone near the tag'), findsOneWidget);
    expect(find.text('Start iPhone scan'), findsNothing);
    expect(reader.scans, hasLength(1), reason: 'listens on open');

    // A tag that isn't LazyTax's: say so and keep listening.
    reader.scans.last.complete(const Ok(NfcScanResult(NfcTagKind.unusable)));
    await tester.pump();
    expect(find.textContaining('isn’t a LazyTax tag'), findsOneWidget);
    expect(reader.scans, hasLength(2));

    reader.scans.last.complete(
      const Ok(NfcScanResult(NfcTagKind.lazytax, tagId: 'tag-1')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(TapCompleteView), findsOneWidget);
    expect(posts(h), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('Check in without the tag stops the scan and checks in by '
      'hand; Cancel does nothing', (tester) async {
    final reader = TagCheckInSheet.reader = FakeReader(NfcState.on);
    final h = tagHabit();
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    await openSheet(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(reader.cancels, 1);
    expect(posts(h), isEmpty);

    await openSheet(tester);
    await tester.tap(find.text('Check in without the tag'));
    await tester.pumpAndSettle();
    expect(reader.cancels, 2);
    expect(posts(h), hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('iPhone waits for Start before opening Apple’s scanner', (
    tester,
  ) async {
    final reader = TagCheckInSheet.reader = FakeReader(NfcState.on, ios: true);
    final h = tagHabit();
    await h.start();
    await pumpScreen(tester, h, const DashboardView());
    await openSheet(tester);
    expect(reader.scans, isEmpty);
    await tester.tap(find.text('Start iPhone scan'));
    await tester.pump();
    expect(reader.scans, hasLength(1));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  for (final (nfc, text) in [
    (NfcState.off, 'NFC is off. Turn it on in Settings to scan.'),
    (NfcState.none, 'This phone has no tag reader.'),
  ]) {
    testWidgets('${nfc.name}: the sheet says so and offers only the hand '
        'check-in', (tester) async {
      final reader = TagCheckInSheet.reader = FakeReader(nfc);
      final h = tagHabit();
      await h.start();
      await pumpScreen(tester, h, const DashboardView());
      await openSheet(tester);
      expect(find.text(text), findsOneWidget);
      expect(find.text('Hold your phone near the tag'), findsNothing);
      expect(reader.scans, isEmpty);
      await tester.tap(find.text('Check in without the tag'));
      await tester.pumpAndSettle();
      expect(posts(h), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  }
}
