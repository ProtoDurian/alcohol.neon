import 'package:alcohol_neon/features/quest/invite_code_sheet.dart';
import 'package:alcohol_neon/features/quest/today_quests.dart';
import 'package:alcohol_neon/generated/zinc/models/challenge_res.dart';
import 'package:alcohol_neon/generated/zinc/models/habit_overview_habit_res.dart';
import 'package:flutter_test/flutter_test.dart';

HabitOverviewHabitRes habit(String id, String quest) =>
    HabitOverviewHabitRes.fromJson({
      'id': id,
      'name': id,
      'enabled': true,
      'days': List.filled(7, true),
      'stake': {'amount': 0, 'currency': 'USD'},
      'version': {'id': 'v-$id', 'version': 1, 'isActive': true},
      'timeLeftToEodMinutes': 120,
      'challengeId': quest,
      'status': {
        'currentStreak': 0,
        'maxStreak': 0,
        'isCompleteToday': false,
        'todayStatus': 'not_applicable',
        'week': <String, Object?>{},
      },
    });

ChallengeRes quest(String id, int streak, List<(String, String)> today) =>
    ChallengeRes.fromJson({
      'id': id,
      'name': id,
      'lengthDays': 30,
      'allowNfc': false,
      'allowStrava': false,
      'allowGrace': true,
      'autoLetIn': true,
      'status': 'active',
      'host': {'userId': 'a', 'username': 'a'},
      'streak': {'current': streak, 'best': streak},
      'grace': {'left': 1, 'total': 2},
      'me': {
        'isHost': false,
        'muted': false,
        'practice': false,
        'resting': false,
        'canUseStrava': true,
      },
      'today': {
        'done': today.where((t) => t.$2 == 'done').length,
        'taking': today.length,
        'members': [
          for (final t in today)
            {
              'user': {'userId': t.$1, 'username': t.$1},
              'status': t.$2,
              'nudged': false,
              'canNudge': true,
            },
        ],
      },
    });

void main() {
  group('questWidgetData', () {
    test('picks the open quest over a longer streak that is done', () {
      final quests = {
        'long': quest('long', 40, [('mia', 'done')]),
        'short': quest('short', 3, [('sam', 'not_yet')]),
      };
      final data = questWidgetData([
        (habit: habit('h1', 'long'), done: true),
        (habit: habit('h2', 'short'), done: false),
      ], quests)!;
      expect(data['id'], 'short');
      expect(data['versionId'], 'v-h2', reason: 'Check in completes it');
      expect(data['done'], false);
    });

    test('among open quests, the longest streak needs you most', () {
      final quests = {'a': quest('a', 5, []), 'b': quest('b', 12, [])};
      final data = questWidgetData([
        (habit: habit('h1', 'a'), done: false),
        (habit: habit('h2', 'b'), done: false),
      ], quests)!;
      expect(data['id'], 'b');
      expect(data['streak'], 12);
    });

    test('big groups show 3 faces, then "+N"; done friends first', () {
      final today = [
        ('ana', 'not_yet'),
        ('ben', 'done'),
        ('cy', 'not_yet'),
        ('dee', 'not_yet'),
        ('eve', 'not_yet'),
        ('fay', 'not_yet'),
      ];
      final data = questWidgetData(
        [(habit: habit('h', 'q'), done: false)],
        {'q': quest('q', 1, today)},
      )!;
      expect(data['faces'], [
        {'l': 'B', 'd': true},
        {'l': 'A', 'd': false},
        {'l': 'C', 'd': false},
        {'l': '+3', 'd': false},
      ]);
    });

    test('no quest today clears the widget', () {
      expect(questWidgetData([], const {}), isNull);
    });
  });

  group('inviteCodeFrom', () {
    test('reads the code from a pasted quest link, keeping its case', () {
      expect(
        inviteCodeFrom(
          'Join my quest\nWalk 20 min\nhttps://t.lazytax.club/c/k7Pq2XwT9a',
        ),
        'k7Pq2XwT9a',
      );
    });

    test('takes a typed code and refuses other text', () {
      expect(inviteCodeFrom('  k7Pq2XwT9a '), 'k7Pq2XwT9a');
      expect(inviteCodeFrom('see you at 6'), isNull);
      expect(inviteCodeFrom('https://t.lazytax.club/f/abcdefgh'), isNull);
    });
  });
}
