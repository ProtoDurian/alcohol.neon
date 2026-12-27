import 'dart:convert';

import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/data/challenge_repository.dart';
import 'package:alcohol_neon/data/circle_repository.dart';
import 'package:alcohol_neon/data/inbox_repository.dart';
import 'package:alcohol_neon/features/friends/friends_view.dart';
import 'package:alcohol_neon/features/inbox/inbox_kind.dart';
import 'package:alcohol_neon/features/quests/challenge_view.dart';
import 'package:alcohol_neon/features/quests/history_view.dart';
import 'package:alcohol_neon/features/quests/join_view.dart';
import 'package:alcohol_neon/features/quests/quest_copy.dart';
import 'package:alcohol_neon/features/quests/quest_target.dart';
import 'package:alcohol_neon/features/quests/results_view.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A challenge as zinc sends it, with [day] and [me] overridable.
ChallengeRes challenge({
  Map<String, Object?>? day,
  Map<String, Object?> me = const {},
  List<Object?> waiting = const [],
  Map<String, Object?> streak = const {'current': 4, 'best': 5},
}) => ChallengeRes.fromJson({
  'id': 'ch1',
  'circleId': 'c1',
  'circleName': 'Lunch crew',
  'task': 'Walk 20 min',
  'daysOfWeek': ['Monday', 'Wednesday', 'Friday'],
  'startDate': '2027-03-08',
  'endDate': '2027-03-21',
  'weeks': 2,
  'checks': 6,
  'status': 'active',
  'streak': streak,
  'me': {
    'status': 'joined',
    'timezone': 'Asia/Singapore',
    'graceLeft': 1,
    'todayStatus': 'open',
    ...me,
  },
  'day': day,
  'waitingDates': waiting,
});

void main() {
  group('48 hours before the start', () {
    test('a Mon/Wed/Fri invite sent Monday noon UTC starts Friday', () {
      // Wed 3 Mar midnight in UTC+14 is 2 Mar 10:00 UTC, 22 h away; Fri 5
      // Mar's is 4 Mar 10:00 UTC, 70 h away.
      final start = earliestStart(DateTime.utc(2027, 3, 1, 12), [1, 3, 5]);
      expect(start, DateTime(2027, 3, 5));
    });

    test('exactly 48 hours counts; a minute less does not', () {
      // 5 Mar midnight in UTC+14 is 4 Mar 10:00 UTC.
      final daily = [1, 2, 3, 4, 5, 6, 7];
      expect(
        earliestStart(DateTime.utc(2027, 3, 2, 10), daily),
        DateTime(2027, 3, 5),
      );
      expect(
        earliestStart(DateTime.utc(2027, 3, 2, 10, 1), daily),
        DateTime(2027, 3, 6),
      );
    });
  });

  test('2 weeks of Mon, Wed, Fri from 8 Mar is 6 walks ending 19 Mar', () {
    final dates = scheduleDates(DateTime(2027, 3, 8), 2, [5, 1, 3]);
    expect(dates.length, 6);
    expect(dates.first, DateTime(2027, 3, 8));
    expect(dates.last, DateTime(2027, 3, 19));
    expect(scheduleSummary([5, 1, 3], 6), 'Mon, Wed, Fri · 6 checks');
    expect(dateRange(dates.first, dates.last), '8 Mar – 19 Mar');
  });

  test('team lists put me first and keep everyone else in zinc order', () {
    expect(meFirst(['mia', 'sam', 'me', 'jo'], (n) => n == 'me'), [
      'me',
      'mia',
      'sam',
      'jo',
    ]);
    expect(meFirst(['mia', 'sam'], (n) => n == 'me'), ['mia', 'sam']);
  });

  test('copy matches the mockup', () {
    expect(nudgeText('Walk 20 min'), 'Want to walk today?');
    expect(nudgeText('Read 10 pages'), 'Want to read 10 pages today?');
    expect(nudgeText('QA read 10 min'), 'Want to QA read 10 min today?');
    expect(nameList(['Mia', 'Sam', 'Jo']), 'Mia, Sam and Jo');
    expect(
      joinBy(DateTime(2027, 3, 8, 12), 'Asia/Singapore'),
      'Join by 8 Mar, noon Singapore time',
    );
    expect(unfriendMessage(['Lunch crew']), contains('stay in Lunch crew'));
  });

  group('push and Inbox open the right screen', () {
    test('invites open the join screen', () {
      expect(
        questTarget('circle_invite', {'inviteId': 'i1', 'circleId': 'c1'}),
        isA<JoinInviteTarget>().having((t) => t.inviteId, 'id', 'i1'),
      );
      expect(
        questTarget('challenge_invite', {'challengeId': 'ch1'}),
        isA<JoinChallengeTarget>(),
      );
    });

    test('an open day opens the check; a confirmed day opens history', () {
      final d = {'challengeId': 'ch1', 'date': '2027-03-19'};
      expect(
        questTarget('challenge_day', d, title: '3 friends finished'),
        isA<ChallengeTarget>(),
      );
      expect(
        questTarget('challenge_day', d, title: 'Streak +1'),
        isA<HistoryTarget>(),
      );
    });

    test('FCM string data and Inbox JSON text read the same', () {
      expect(questData({'kind': 'x', 'challengeId': 'ch1', 'date': ''}), {
        'kind': 'x',
        'challengeId': 'ch1',
      });
      expect(questData('{"challengeId":"ch1"}'), {'challengeId': 'ch1'});
      expect(questData('not json'), isEmpty);
    });

    test('a friend request is not mistaken for a friend quest item', () {
      final n = InboxNotificationRes(
        id: 'n1',
        kind: 'challenge_results',
        title: 'Your results are ready',
        body: 'Walk 20 min · 5 of 6 days',
        data: '{"challengeId":"ch1"}',
      );
      expect(
        inboxKindOf(n),
        isA<QuestInboxNotice>().having(
          (k) => k.target,
          'target',
          isA<ResultsTarget>(),
        ),
      );
      final req = InboxNotificationRes(
        id: 'n2',
        kind: 'friend_request',
        title: 'priya',
        body: '',
        data: '{"requestId":"r1"}',
      );
      expect(inboxKindOf(req), isA<FriendRequestNotice>());
    });
  });

  group('challenge message', () {
    Map<String, Object?> day(String message) => {
      'date': '2027-03-19',
      'done': 3,
      'taking': 4,
      'members': [],
      'message': message,
    };

    test('waiting, done, all done', () {
      expect(
        challengeMessage(challenge(day: day('waiting')), CheckState.idle),
        (
          title: 'Your walk is due today',
          body: 'Finish by midnight in Singapore.',
        ),
      );
      expect(
        challengeMessage(challenge(day: day('done')), CheckState.idle).title,
        'You’re done',
      );
      expect(
        challengeMessage(challenge(day: day('all_done')), CheckState.idle),
        (
          title: 'Everyone finished!',
          body: 'We’ll confirm the streak after everyone’s day closes.',
        ),
      );
    });

    test('an earlier date still open is named beside today', () {
      final ch = challenge(
        day: day('done'),
        waiting: [
          {'date': '2027-03-15', 'waitingFor': 1},
        ],
      );
      expect(
        challengeMessage(ch, CheckState.idle).body,
        'Your check is saved. Monday · Waiting for 1 check.',
      );
    });

    test('app state beats zinc: saving and failed never count as done', () {
      final ch = challenge(day: day('done'));
      expect(
        challengeMessage(ch, CheckState.saving).title,
        'Saving your check…',
      );
      expect(challengeMessage(ch, CheckState.failed), (
        title: 'Your walk didn’t save',
        body: 'Your team hasn’t been notified.',
      ));
    });

    test('my used grace day says Streak held, only to me', () {
      final ch = challenge(
        day: day('waiting'),
        me: {'todayStatus': 'protected', 'graceLeft': 0},
      );
      expect(challengeMessage(ch, CheckState.idle), (
        title: 'Streak held',
        body: 'You used your grace day. The team stays at 4.',
      ));
    });
  });

  test('the week strip runs Monday to Sunday around the current date', () {
    HistoryDateRes h(int day, String result) =>
        HistoryDateRes(date: DateTime(2027, 3, day), result: result);
    // Fri 19 Mar; the week before it is outside the strip.
    final week = weekMarks(DateTime(2027, 3, 19), [
      h(19, 'waiting'),
      h(17, 'everyone_finished'),
      h(16, 'reset'),
      h(15, 'held'),
      h(12, 'everyone_finished'),
    ]);
    expect(week.first.date, DateTime(2027, 3, 15));
    expect(week.last.date, DateTime(2027, 3, 21));
    expect(week.map((d) => d.mark), [
      WeekMark.held,
      WeekMark.reset,
      WeekMark.finished,
      WeekMark.plain,
      WeekMark.plain,
      WeekMark.plain,
      WeekMark.plain,
    ]);
    // A Sunday belongs to the week that started the Monday before.
    expect(
      weekMarks(DateTime(2027, 3, 21), []).first.date,
      DateTime(2027, 3, 15),
    );
  });

  test('dead links map to their Back to Friends screens', () {
    Problem p(String id) =>
        Problem(type: 'https://zinc/problems/$id', title: 'x', status: 410);
    expect(deadInvite(p('invite_expired'))?.title, 'This link expired');
    expect(
      deadInvite(p('invite_link_revoked'))?.title,
      'This link is no longer active',
    );
    expect(
      deadInvite(p('circle_full'))?.body,
      'This circle already has 10 people.',
    );
    expect(deadInvite(p('validation_error')), isNull);
  });

  test('history never says grace day for someone else', () {
    expect(historyStatus('grace_used'), 'Grace day used');
    expect(historyStatus('protected'), 'Protected');
    expect(
      historyLine(HistoryDateRes(date: DateTime(2027, 3, 19), result: 'held')),
      'Streak held',
    );
  });

  test('results summary', () {
    final r = ResultsRes.fromJson({
      'final': true,
      'together': 5,
      'scheduledDays': 6,
      'bestStreak': 3,
      'graceDaysUsed': 1,
      'dates': [],
    });
    expect(
      resultsSummary(r, 'Walk 20 min'),
      'You walked together on 5 of 6 days. Best streak: 3. 1 grace day used.',
    );
  });

  group('contract parsing', () {
    test('the range ends on the last check, not zinc\'s week end', () {
      // pichu: 2 weeks from Fri 25 Dec end on Thu 7 Jan, a rest day.
      final ch = ChallengeRes.fromJson({
        'id': 'ch1',
        'task': 'Read 10 min',
        'daysOfWeek': ['Monday', 'Wednesday', 'Friday'],
        'startDate': '2026-12-25',
        'endDate': '2027-01-07',
        'weeks': 2,
      });
      expect(ch.lastCheck, DateTime(2027, 1, 6));
      expect(dateRange(ch.startDate, ch.lastCheck), '25 Dec – 6 Jan');
    });

    test(
      'circle cards without members take them from the circle page',
      () async {
        // pichu's list has no members; c2's page fails and keeps the card as is.
        final api = ApiClient(
          baseUrl: Uri.parse('https://zinc.test'),
          tokenProvider: () async => 'token',
          client: MockClient((r) async {
            final body = switch (r.url.path) {
              '/api/v1.0/Circle/me' => {
                'invites': [],
                'circles': [
                  for (final id in ['c1', 'c2'])
                    {
                      'id': id,
                      'name': 'Lunch crew',
                      'memberCount': 3,
                      'owner': {'userId': 'u-mia', 'username': 'mia'},
                      'challenges': [],
                    },
                ],
              },
              '/api/v1.0/Circle/me/c1' => {
                'id': 'c1',
                'members': [
                  for (final n in ['mia', 'me', 'sam'])
                    {
                      'user': {'userId': 'u-$n', 'username': n},
                      'role': 'member',
                    },
                ],
              },
              _ => null,
            };
            return body == null
                ? http.Response('', 500)
                : http.Response(
                    jsonEncode(body),
                    200,
                    headers: {'content-type': 'application/json'},
                  );
          }),
        );
        final res = await CircleRepository(api).mine('me');
        final cards = (res as Ok<MyCirclesRes>).value.circles;
        expect(cards[0].members.map((m) => m.username), ['mia', 'me', 'sam']);
        expect(cards[1].members, isEmpty);
      },
    );

    test('weekday names become DateTime weekdays; joined comes from either '
        'participant shape', () {
      final ch = ChallengeRes.fromJson({
        'id': 'ch1',
        'task': 'Walk 20 min',
        'daysOfWeek': ['Monday', 'Friday', 'Sunday'],
        'startDate': '2027-03-08',
        'participants': [
          {'userId': 'u-mia', 'username': 'mia'},
          {
            'user': {'userId': 'u-sam', 'username': 'sam'},
            'status': 'invited',
          },
        ],
      });
      expect(ch.days, [1, 5, 7]);
      expect(ch.joined.map((u) => u.username), ['mia']);
    });

    test('create sends weekday names and an ISO start date', () {
      final json = CreateChallengeReq(
        circleId: 'c1',
        task: 'Walk 20 min',
        days: [1, 3, 5],
        startDate: DateTime(2027, 3, 8),
        weeks: 2,
        teamUserIds: ['u-mia'],
        habit: const ChallengeHabitReq(timezone: 'Asia/Singapore'),
      ).toJson();
      expect(json['daysOfWeek'], ['Monday', 'Wednesday', 'Friday']);
      expect(json['startDate'], '2027-03-08');
    });

    test('slots are full at the limit, separate from personal habits', () {
      final s = SlotsRes.fromJson({
        'tier': 'free',
        'used': 2,
        'limit': 2,
        'personal': {'used': 2, 'limit': 2},
      });
      expect(s.full, isTrue);
      expect(SlotsRes.fromJson({'used': 1, 'limit': 2}).full, isFalse);
    });

    test('Today finds a challenge habit by challengeId', () {
      ChallengeHabits.read({
        'habits': [
          {'id': 'h1', 'challengeId': 'ch1'},
          {'id': 'h2', 'challengeId': null},
        ],
      });
      expect(ChallengeHabits.of('h1'), 'ch1');
      expect(ChallengeHabits.of('h2'), isNull);
      final mine = MyCirclesRes.fromJson({
        'invites': [],
        'circles': [
          {
            'id': 'c1',
            'name': 'Lunch crew',
            'challenges': [
              {
                'id': 'ch1',
                'task': 'Walk 20 min',
                'status': 'ended',
                'today': {'date': '2027-03-19', 'done': 2, 'taking': 4},
              },
            ],
          },
        ],
      });
      final (circle, ch) = mine.challenge('ch1')!;
      expect(
        '${circle.name} · ${ch.today!.done} of ${ch.today!.taking} done',
        'Lunch crew · 2 of 4 done',
      );
    });
  });
}
