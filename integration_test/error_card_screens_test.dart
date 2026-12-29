// Error cards on a real phone, for side-by-side checks with the approved
// mockup (error-cards, option A): inline, full page, sheet and toast, with
// Details open, in light and dark. No network and no account.
// Android: gh workflow run android-e2e.yaml -f test=integration_test/error_card_screens_test.dart \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/error_card_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/features/quest/quest_style.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart' show initQaBinding;

Problem _zinc(String code, int status, {Map<String, dynamic>? data}) => Problem(
  type: 'https://api.zinc.example/docs/pichu/alcohol/zinc/api/v1/$code',
  title: 'Server title',
  status: status,
  detail: 'Server detail',
  traceId: '00-eef1596eaf847f160beec0e3924cf5df-dddeebe3d1f5aa69-01',
  data: data,
  request: 'PUT /api/v1.0/Habit/{id}/{id}',
  at: DateTime(2026, 12, 29, 9, 41),
);

final _offline = Problem.local('Offline', type: 'neon:offline');
final _server = Problem(
  type: 'about:blank',
  title: 'An error occurred',
  status: 500,
  traceId: '00-eef1596eaf847f160beec0e3924cf5df-dddeebe3d1f5aa69-01',
  at: DateTime(2026, 12, 29, 9, 41),
);

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 1200]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Widget opener(String label, void Function(BuildContext) open) => Builder(
    builder: (c) => Center(
      child: TextButton(onPressed: () => open(c), child: Text(label)),
    ),
  );

  final scenes = <(String, Widget, String?)>[
    (
      'inline-today',
      ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const SizedBox(height: 200),
          ErrorCard(
            problem: _offline,
            screen: 'today',
            doing: 'tick Run',
            onRetry: () {},
            onDismiss: () {},
          ),
        ],
      ),
      null,
    ),
    (
      'inline-many',
      ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final p in [
            _zinc('habit_day_not_open', 404, data: {'dayStatus': 'done'}),
            _zinc('habit_day_locked', 400),
            _zinc(
              'tier_insufficient',
              400,
              data: {'limitKey': 'ent.habits.max', 'limitValue': 5},
            ),
            _zinc('subscription_charge_failed', 402),
          ]) ...[
            ErrorCard(problem: p, screen: 'x', name: 'Run', onDismiss: () {}),
            const SizedBox(height: 14),
          ],
        ],
      ),
      null,
    ),
    (
      'inline-details',
      ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ErrorCard(
            problem: _server,
            screen: 'habit_editor',
            doing: 'save Run',
            onRetry: () {},
          ),
        ],
      ),
      'Details',
    ),
    for (final (n, p) in [
      ('down', Problem.local('Timeout', type: 'neon:timeout')),
      ('offline', _offline),
      ('link', _zinc('invite_expired', 410)),
      ('signin', _zinc('unauthenticated', 401)),
    ])
      (
        'full-$n',
        ErrorPage(
          problem: p,
          screen: 'x',
          onRetry: () {},
          actionLabel: n == 'link' ? 'Go to Today' : null,
        ),
        null,
      ),
    (
      'full-details',
      ErrorPage(
        problem: _server,
        screen: 'quests',
        doing: 'open Quests',
        onRetry: () {},
      ),
      'Details',
    ),
    (
      'toast',
      opener(
        'open',
        (c) => showErrorToast(
          c,
          _offline,
          screen: 'quest',
          failed: 'No nudge sent',
          onRetry: () {},
        ),
      ),
      'open',
    ),
    (
      'sheet',
      opener(
        'open',
        (c) => showErrorSheet(
          c,
          _zinc('subscription_charge_failed', 402),
          screen: 'settings',
        ),
      ),
      'open',
    ),
  ];

  testWidgets('Error card screens', (tester) async {
    ErrorDetails.override = true;
    var converted = false;
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final (name, body, tap) in scenes) {
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightFor(AppColour.sky),
            darkTheme: AppTheme.darkFor(AppColour.sky),
            themeMode: mode,
            home: Builder(
              builder: (c) => Scaffold(
                backgroundColor: QuestInk.of(c).bg,
                body: SafeArea(child: body),
              ),
            ),
          ),
        );
        await wait(tester, 1500);
        if (tap != null) {
          await tester.tap(find.text(tap).last);
          await wait(tester);
        }
        if (Platform.isAndroid && !converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.takeScreenshot('$name-${mode.name}-$platform');
        await tester.pumpWidget(const SizedBox.shrink());
        await wait(tester, 300);
      }
    }
    ErrorDetails.override = null;
  });
}
