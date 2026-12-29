import 'package:alcohol_neon/features/quest/quest_page_view.dart';
import 'package:alcohol_neon/generated/zinc/models/challenge_res.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A newer zinc can send a quest or member status this app doesn't know.
/// The quest page then offers nothing to do, and never nudges that friend.
void main() {
  ChallengeRes quest(
    String status, {
    List<(String, String)> today = const [],
  }) => ChallengeRes.fromJson({
    'id': 'q1',
    'name': 'Run 5 km',
    'lengthDays': 30,
    'allowNfc': false,
    'allowStrava': false,
    'allowGrace': true,
    'autoLetIn': true,
    'status': status,
    'host': {'userId': 'a', 'username': 'mia'},
    'streak': {'current': 4, 'best': 4},
    'grace': {'left': 1, 'total': 2},
    'me': {
      'isHost': false,
      'muted': false,
      'practice': false,
      'resting': false,
      'canUseStrava': true,
      'todayStatus': 'done',
      'habitId': 'h1',
    },
    'today': {
      'done': 1,
      'taking': today.length + 1,
      'members': [
        for (final (name, status) in today)
          {
            'user': {'userId': name, 'username': name},
            'status': status,
            'nudged': false,
            'canNudge': true,
          },
      ],
    },
  });

  Future<void> show(WidgetTester tester, ChallengeRes q) async {
    await tester.pumpWidget(const SizedBox.shrink()); // a fresh page
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: QuestPageView(id: q.id, preview: q, previewHistory: const []),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('an unknown quest status offers nothing to do', (tester) async {
    await show(tester, quest('paused', today: [('bo', 'not_yet')]));

    expect(find.text('Update LazyTax to see this quest.'), findsOneWidget);
    expect(find.text('Check in'), findsNothing);
    expect(find.textContaining('Nudge'), findsNothing);
  });

  testWidgets('a stopped quest says so', (tester) async {
    await show(tester, quest('cancelled'));

    expect(find.text('This quest was stopped.'), findsOneWidget);
  });

  testWidgets('only a friend who is not yet done can be nudged', (
    tester,
  ) async {
    await show(tester, quest('active', today: [('bo', 'not_yet')]));
    expect(find.text('Nudge bo'), findsOneWidget);

    await show(tester, quest('active', today: [('bo', 'away')]));
    expect(find.textContaining('Nudge'), findsNothing);
  });
}
