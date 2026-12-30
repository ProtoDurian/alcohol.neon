import 'package:alcohol_neon/features/quest/join_quest_view.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

/// A quest can fill while its invite page is open. Join then fails with
/// quest_full. That is not an error: the page shows what the reload found
/// (full), with no error sheet, instead of offering Join on a stale preview.
/// Other join failures still get the sheet. A full quest offers "Start my
/// own": the same quest, filled in, to start with their own friends.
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

  Map<String, Object?> preview(int members) => {
    'quest': {
      'id': 'q1',
      'name': 'Run club',
      'cover': 'walk',
      'task': 'Walk 20 minutes',
      'habit': 'Walk',
      'goalAmount': 20,
      'goalUnit': 'minutes',
      'daysOfWeek': ['Monday'],
      'lengthDays': 45,
      'status': 'active',
      'allowNfc': true,
      'allowStrava': false,
      'autoLetIn': true,
      'allowGrace': true,
    },
    'inviter': {'userId': 'm0', 'username': 'Mia'},
    'members': [
      for (var i = 0; i < members; i++) {'userId': 'm$i', 'username': 'F$i'},
    ],
    'memberCount': members,
    'full': members >= 20,
    'canUseStrava': false,
    'expiresAt': '2027-01-03T00:00:00Z',
  };

  testWidgets('a quest that filled while open shows full, with no sheet', (
    tester,
  ) async {
    var joins = 0;
    final h = SessionHarness(
      respond: (req) async {
        final path = req.url.path;
        if (req.method == 'POST' && path.endsWith('/join')) {
          joins++;
          return jsonResponse({
            'type':
                'https://zinc.test/docs/pichu/alcohol/zinc/api/v1/quest_full',
            'title': 'Quest Full',
            'status': 409,
            'detail': 'This quest already has 20 friends.',
          }, 409);
        }
        if (path.endsWith('/link/k7Pq2XwT9a')) {
          return jsonResponse(preview(joins == 0 ? 19 : 20));
        }
        return null;
      },
    );
    await h.start();
    await tester.pumpWidget(
      ChangeNotifierProvider<SessionController>.value(
        value: h.session,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const JoinQuestView(code: 'k7Pq2XwT9a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);

    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    // A full quest is not an error: no sheet, the page itself says full.
    expect(find.text('Ask your friend to start another.'), findsNothing);
    expect(find.text('OK'), findsNothing);
    expect(find.text('Join'), findsNothing);
    expect(find.text('This quest is full'), findsOneWidget);
    expect(find.text('Start the same one with your friends.'), findsOneWidget);
    expect(joins, 1);

    // Start my own: the same habit, goal, days and length, not the defaults.
    final handle = tester.ensureSemantics();
    await tester.tap(find.text('Start my own'));
    await tester.pumpAndSettle();
    expect(find.text('Your quest'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.bySemanticsLabel('Goal: 20 minutes. Change'), findsOneWidget);
    expect(find.bySemanticsLabel('Days: Monday. Change'), findsOneWidget);
    expect(find.bySemanticsLabel('Length: 45 days. Change'), findsOneWidget);
    expect(joins, 1);
    handle.dispose();

    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });

  testWidgets('another join failure still shows the sheet', (tester) async {
    final h = SessionHarness(
      respond: (req) async {
        final path = req.url.path;
        if (req.method == 'POST' && path.endsWith('/join')) {
          return jsonResponse({
            'type':
                'https://zinc.test/docs/pichu/alcohol/zinc/api/v1/invite_expired',
            'title': 'Invite Expired',
            'status': 410,
          }, 410);
        }
        if (path.endsWith('/link/k7Pq2XwT9a')) return jsonResponse(preview(5));
        return null;
      },
    );
    await h.start();
    await tester.pumpWidget(
      ChangeNotifierProvider<SessionController>.value(
        value: h.session,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const JoinQuestView(code: 'k7Pq2XwT9a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    expect(find.text('This link has expired'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });
}
