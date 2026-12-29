import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/features/quest/start_quest_view.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

/// A waiting quest I host for Run, cover `run`, 30 days.
Map<String, Object?> _waiting(String id) => {
  'id': id,
  'name': 'Run',
  'cover': 'run',
  'habit': 'Run',
  'lengthDays': 30,
  'allowNfc': true,
  'allowStrava': false,
  'allowGrace': true,
  'autoLetIn': true,
  'status': 'waiting',
  'host': {'userId': 'user-1', 'username': 'me'},
  'streak': {'current': 0, 'best': 0},
  'grace': {'left': 2, 'total': 2},
  'me': {
    'isHost': true,
    'muted': false,
    'practice': false,
    'resting': false,
    'canUseStrava': false,
    'todayStatus': 'not_yet',
    'habitId': 'h1',
  },
};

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

  // An older identical waiting quest exists; Create gets a 500, and the new
  // quest is there on reload only when it really was made.
  for (final made in [true, false]) {
    testWidgets('Create quest gets a 500 with an older identical quest: '
        '${made ? 'the new one opens' : 'the error card, not the old one'}', (
      tester,
    ) async {
      var created = false;
      final h = SessionHarness(
        respond: (r) async {
          if (!r.url.path.endsWith('/Challenge/user-1')) return null;
          if (r.method == 'POST') {
            created = made;
            return http.Response('', 500);
          }
          return jsonResponse({
            'quests': [if (created) _waiting('q-new'), _waiting('q-old')],
          });
        },
      );
      await h.start();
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
            theme: AppTheme.light,
            home: const QuestDraftView(habit: 'Run', cover: 'run'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create quest'));
      // The ready page keeps moving, so it never settles.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      if (made) {
        final ready = tester.widget<QuestReadyView>(
          find.byType(QuestReadyView),
        );
        expect(ready.quest.id, 'q-new');
        expect(find.byType(ErrorCard), findsNothing);
      } else {
        expect(find.byType(QuestReadyView), findsNothing);
        expect(find.byType(ErrorCard), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      h.dispose();
    });
  }
}
