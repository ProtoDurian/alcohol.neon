import 'package:alcohol_neon/features/quest/invite_code_sheet.dart';
import 'package:alcohol_neon/features/quest/quest_starters.dart';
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

  group('parseHabit', () {
    (String, double?, String?) parts(String typed) {
      final t = parseHabit(typed);
      return (t.habit, t.amount, t.unit);
    }

    test('splits the goal off the end, in the list spelling', () {
      expect(parts('Practise guitar 15 minutes'), (
        'Practise guitar',
        15,
        'minutes',
      ));
      expect(parts('Run 5 km a day'), ('Run', 5, 'km'));
      expect(parts('Walk 1 hr'), ('Walk', 1, 'hours'));
      expect(parts('Swim 2,5 miles'), ('Swim', 2.5, 'mi'));
    });

    test('a number alone is times; another word is the host own unit', () {
      expect(parts('Push ups 20'), ('Push ups', 20, 'times'));
      expect(parts('Drink 2 litres'), ('Drink', 2, 'litres'));
    });

    test('keeps the whole text when there is no goal it can use', () {
      expect(parts('Journal'), ('Journal', null, null));
      expect(parts('20 minutes'), ('20 minutes', null, null));
      expect(parts('Walk 0 minutes'), ('Walk 0 minutes', null, null));
      expect(parts('Walk 100001 steps'), ('Walk 100001 steps', null, null));
    });
  });

  group('questName', () {
    test('is the task when it fits 40 characters', () {
      expect(questName('Read', 10, 'pages'), 'Read 10 pages');
    });

    test('drops the goal before cutting the habit', () {
      const habit = 'Practise the guitar with my sister'; // 34
      expect(questName(habit, 15, 'minutes'), habit);
    });

    test('cuts a long habit at a word, 40 characters at most', () {
      final name = questName(
        'Practise the guitar slowly with my little sister after dinner',
        null,
        null,
      );
      expect(name, 'Practise the guitar slowly with my…');
      expect(name.length, lessThanOrEqualTo(40));
    });
  });

  group('measureOf', () {
    test('matches what Strava can count: time and distance only', () {
      expect(measureOf(null), 'done');
      expect(measureOf('hours'), 'time');
      expect(measureOf('mi'), 'distance');
      expect(measureOf('pages'), 'count');
      expect(measureOf('litres'), 'count');
    });
  });

  group('ownGoalStep', () {
    test('steps minutes by 5, in both spellings zinc has used', () {
      expect(ownGoalStep('minutes'), 5);
      expect(ownGoalStep('min'), 5);
      expect(ownGoalStep('hours'), 0.5);
      expect(ownGoalStep('km'), 0.5);
    });
  });
}
