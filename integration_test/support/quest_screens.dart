// Friend quest screens for side-by-side checks with the approved mockup
// ("Friend quest options", version 2): the Friends tab, New quest and its
// sheets, the invite sheet, Join with Strava, the quest page (waiting, Day 1,
// Today first, 20 friends, practice day, the end), settings and Today's quest
// card, in light and dark. A fake zinc stands in for the network: no account.
// Three test files run them: quest_create_screens_test.dart (Start a quest),
// quest_full_screens_test.dart (quest full) and quest_screens_test.dart (the rest).
// Android: gh workflow run android-e2e.yaml -f test=integration_test/<file> \
//   -f account=none -f peer_account=none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/<file> --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/quest/join_quest_view.dart';
import 'package:alcohol_neon/features/quest/quest_home_view.dart';
import 'package:alcohol_neon/features/quest/quest_page_view.dart';
import 'package:alcohol_neon/features/quest/quest_settings_view.dart';
import 'package:alcohol_neon/features/quest/start_quest_view.dart';
import 'package:alcohol_neon/generated/zinc/models/challenge_res.dart';
import 'package:alcohol_neon/generated/zinc/models/history_date_res.dart';
import 'package:alcohol_neon/generated/zinc/models/join_preview_res.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../test/support/session_harness.dart';
import 'qa.dart' show initQaBinding;

Map<String, Object?> _user(String n) => n == 'You'
    ? {'userId': 'user-1', 'username': 'Yan'}
    : {'userId': n, 'username': n};

/// A quest as zinc sends it; [today] is (name, status) for each member.
Map<String, Object?> _quest(
  String name,
  List<(String, String)> today, {
  String status = 'active',
  int day = 15,
  int streak = 14,
  int grace = 3,
  int graceTotal = 4,
  String mine = 'not_yet',
  bool practice = false,
  bool host = false,
  bool strava = false,
  String cover = 'walk',
  String task = 'Walk 20 min',
}) => {
  'id': name.toLowerCase().replaceAll(' ', '-'),
  'name': name,
  'cover': cover,
  'habit': task.split(' ').first,
  'goalAmount': 20,
  'goalUnit': 'min',
  'activity': strava ? 'run' : null,
  'task': task,
  'daysOfWeek': [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ],
  'lengthDays': 30,
  'allowNfc': true,
  'allowStrava': strava,
  'allowGrace': true,
  'autoLetIn': true,
  'status': status,
  'dayNumber': day,
  'host': _user('Mia'),
  'streak': {'current': streak, 'best': streak},
  'grace': {'left': grace, 'total': graceTotal},
  'me': {
    'status': 'joined',
    'isHost': host,
    'habitId': 'h1',
    'today': '2026-12-17',
    'todayStatus': mine,
    'muted': false,
    'shareDone': true,
    'practice': practice,
    'resting': false,
    'canUseStrava': true,
  },
  'today': {
    'done': today.where((t) => t.$2 == 'done').length,
    'taking': today.length,
    'members': [
      for (final t in today)
        {
          'user': _user(t.$1),
          'status': t.$2,
          'nudged': false,
          'canNudge': true,
        },
    ],
  },
  'members': [
    for (final t in today)
      {
        'user': _user(t.$1),
        'isHost': t.$1 == 'Mia',
        'joinedAt': '2026-12-01T00:00:00Z',
      },
  ],
};

ChallengeRes _q(Map<String, Object?> j) => ChallengeRes.fromJson(j);

List<HistoryDateRes> _history() => [
  for (var d = 3; d <= 16; d++)
    HistoryDateRes(
      date: '2026-12-${d.toString().padLeft(2, '0')}',
      result: d == 8 || d == 15 ? 'covered' : 'everyone_finished',
    ),
];

Map<String, Object?> _historyJson() => {
  'dates': [
    for (final h in _history()) {'date': h.date, 'result': h.result},
  ],
};

final _crew = _quest('Sunday crew', [
  ('Mia', 'done'),
  ('Sam', 'done'),
  ('Jo', 'not_yet'),
  ('You', 'not_yet'),
]);
final _club = _quest(
  'Run club',
  [('Mia', 'done'), ('Ana', 'not_yet'), ('Leo', 'not_yet')],
  streak: 5,
  cover: 'sport:Run',
  task: 'Run 1 km',
);
final _worms = _quest(
  'Book worms',
  [('Ana', 'done'), ('You', 'done')],
  streak: 21,
  cover: 'read',
  task: 'Read 10 min',
  mine: 'done',
);

/// Which friend quest screens one test file takes.
enum QuestShots { create, full, rest }

/// The friend quest screens in light and dark, split in sets: one emulator
/// run can't send back all of them at once, and a run past 3 minutes hangs
/// when the screen recorder starts its second part.
void runQuestScreens(QuestShots set) {
  final create = set == QuestShots.create;
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
  });

  testWidgets(
    switch (set) {
      QuestShots.create => 'Start a quest screens',
      QuestShots.full => 'Quest full screens',
      QuestShots.rest => 'Friend quest screens',
    },
    (tester) async {
      var converted = false;

      /// Shows [screen] (or Today when null), runs [taps], takes a screenshot.
      Future<void> shot(
        String name,
        ThemeMode mode, {
        Widget? screen,
        List<Finder> taps = const [],
        List<Map<String, Object?>> quests = const [],
        List<Map<String, Object?>>? habits,
        String? type,
        bool pro = false,
      }) async {
        final h = SessionHarness(
          habits: habits,
          respond: (http.Request r) async {
            final path = r.url.path;
            if (path.endsWith('/Challenge/user-1')) {
              return jsonResponse({'quests': quests});
            }
            if (path.endsWith('/asks')) return jsonResponse({'asks': []});
            if (pro && path.endsWith('/Subscription/plans')) {
              return jsonResponse([
                {
                  'key': 'pro',
                  'priceCents': 499,
                  'habitsUnlimited': true,
                  'skipsMonthly': 5,
                  'vacationWindowsYearly': 2,
                  'freezeBase': 2,
                  'features': ['proof.strava'],
                },
              ]);
            }
            if (pro && path.endsWith('/Subscription/user-1')) {
              return jsonResponse({'tier': 'pro', 'cancelAtPeriodEnd': false});
            }
            if (path.endsWith('/history')) return jsonResponse(_historyJson());
            if (path.endsWith('/link')) {
              return jsonResponse({
                'code': 'k7Pq2XwT9a',
                'url': 'https://t.lazytax.club/c/k7Pq2XwT9a',
                'expiresAt': '2027-01-03T00:00:00Z',
              });
            }
            if (path.endsWith('/Friend/user-1')) {
              return jsonResponse([
                {'userId': 'sam', 'username': 'Sam'},
                {'userId': 'jo', 'username': 'Jo'},
                {'userId': 'ravi', 'username': 'Ravi'},
              ]);
            }
            if (path.contains('/Challenge/user-1/')) {
              final id = path.split('/').last;
              for (final q in quests) {
                if (q['id'] == id) return jsonResponse(q);
              }
            }
            return null;
          },
        );
        await h.start();
        final links = NfcDeepLinkService(links: () => const Stream.empty());
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SessionController>.value(value: h.session),
              ChangeNotifierProvider<AuthService>.value(value: h.auth),
              ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightFor(AppColour.sky),
              darkTheme: AppTheme.darkFor(AppColour.sky),
              themeMode: mode,
              navigatorObservers: [routeObserver],
              home: screen ?? const DashboardView(),
            ),
          ),
        );
        await wait(tester, 2500);
        if (type != null) {
          await tester.enterText(find.byType(TextField).last, type);
          await wait(tester, 800);
        }
        for (final t in taps) {
          await tester.tap(t.last);
          await wait(tester, 1200);
        }
        if (Platform.isAndroid && !converted) {
          await binding.convertFlutterSurfaceToImage();
          converted = true;
        }
        await binding.takeScreenshot('$name-${mode.name}-$platform');
        await tester.pumpWidget(const SizedBox.shrink());
        await wait(tester, 300);
        links.dispose();
        h.dispose();
      }

      Widget page(Map<String, Object?> q) => QuestPageView(
        id: q['id']! as String,
        preview: _q(q),
        previewHistory: _history(),
      );

      final join = JoinPreviewRes.fromJson({
        'quest': {
          ..._quest('Run club', [], strava: true, cover: 'sport:Run'),
          'task': 'Run 1 km',
        },
        'inviter': _user('Mia'),
        'members': [_user('Mia'), _user('Ana'), _user('Leo')],
        'memberCount': 11,
        'full': false,
        'canUseStrava': false,
        'expiresAt': '2027-01-03T00:00:00Z',
      });

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        if (set == QuestShots.full) {
          // Quest full, option A: the same quest to start with their friends,
          // then the draft it opens, all filled in.
          final full = JoinPreviewRes.fromJson({
            'quest': {
              ..._quest('Walk club', [], task: 'Walk 20 minutes'),
              'goalUnit': 'minutes',
            },
            'inviter': _user('Mia'),
            'members': [
              for (final n in ['Mia', 'Ana', 'Leo']) _user(n),
              for (var i = 4; i <= 20; i++) _user('F$i'),
            ],
            'memberCount': 20,
            'full': true,
            'canUseStrava': false,
            'expiresAt': '2027-01-03T00:00:00Z',
          });
          await shot(
            'qfull-join',
            mode,
            screen: JoinQuestView(code: 'k7Pq2XwT9a', preview: full),
          );
          await shot(
            'qfull-own',
            mode,
            screen: JoinQuestView(code: 'k7Pq2XwT9a', preview: full),
            taps: [find.text('Start my own')],
          );
          continue;
        }
        if (create) {
          // Start a quest, v5: the mockup's flow-1 to flow-11.
          const read = QuestDraftView(
            habit: 'Read',
            cover: 'read',
            amount: 10,
            unit: 'pages',
          );
          const walk = QuestDraftView(
            habit: 'Walk',
            cover: 'walk',
            amount: 20,
            unit: 'minutes',
          );
          Finder line(String label) =>
              find.bySemanticsLabel(RegExp('^$label: '));
          await shot('q04-start', mode, screen: const StartQuestView());
          await shot(
            'q05-type',
            mode,
            screen: const TypeHabitView(),
            type: 'Practise guitar 15 minutes',
          );
          await shot('q06-card', mode, screen: read);
          await shot('q07-amount', mode, screen: read, taps: [line('Goal')]);
          await shot(
            'q07b-own-amount',
            mode,
            screen: read,
            taps: [line('Goal'), find.text('Type my own')],
          );
          await shot('q08-days', mode, screen: read, taps: [line('Days')]);
          await shot('q08b-length', mode, screen: read, taps: [line('Length')]);
          await shot(
            'q09-details',
            mode,
            screen: read,
            taps: [find.bySemanticsLabel('Details')],
          );
          await shot(
            'q09b-strava',
            mode,
            screen: walk,
            taps: [
              find.bySemanticsLabel('Details'),
              find.bySemanticsLabel('Strava'),
            ],
          );
          await shot(
            'q09c-share-tick',
            mode,
            screen: walk,
            pro: true,
            taps: [
              find.bySemanticsLabel('Details'),
              find.bySemanticsLabel('Strava'),
              find.text('Turn on'),
            ],
          );
          final made = _quest(
            'Read 10 pages',
            [('You', 'not_yet')],
            status: 'waiting',
            host: true,
            cover: 'read',
            task: 'Read 10 pages',
          );
          await shot(
            'q09d-ready',
            mode,
            screen: QuestReadyView(quest: _q(made)),
            quests: [made],
          );
          continue;
        }
        await shot('q01-friends-empty', mode, screen: const QuestHomeView());
        await shot(
          'q02-friends-quests',
          mode,
          screen: const QuestHomeView(),
          quests: [_crew, _club, _worms],
        );
        final waiting = _quest(
          'Sunday crew',
          [('You', 'not_yet')],
          status: 'waiting',
          host: true,
        );
        await shot(
          'q10-invite',
          mode,
          screen: page(waiting),
          quests: [waiting],
          taps: [find.text('Invite friends')],
        );
        await shot('q17-waiting', mode, screen: page(waiting));
        await shot(
          'q18-how',
          mode,
          screen: page(waiting),
          taps: [find.text('How it works')],
        );
        await shot(
          'q19-day1',
          mode,
          screen: page(
            _quest(
              'Sunday crew',
              [('You', 'not_yet'), ('Mia', 'not_yet')],
              day: 1,
              streak: 0,
            ),
          ),
        );
        await shot(
          'q20-today',
          mode,
          screen: page(
            _quest('Sunday crew', [
              ('Mia', 'done'),
              ('Sam', 'done'),
              ('You', 'done'),
              ('Jo', 'not_yet'),
            ], mine: 'done'),
          ),
        );
        await shot('q20b-today-open', mode, screen: page(_crew));
        await shot(
          'q23-twenty',
          mode,
          screen: page(
            _quest(
              'Sunday crew',
              [
                ('You', 'done'),
                for (final n in 'MSRABCDEFGHI'.split('')) (n, 'done'),
                for (final n in 'JKLMNOP'.split('')) (n, 'not_yet'),
              ],
              mine: 'done',
              grace: 17,
              graceTotal: 20,
            ),
          ),
        );
        await shot(
          'q16-practice',
          mode,
          screen: page(
            _quest('Sunday crew', [
              ('Mia', 'done'),
              ('Sam', 'done'),
              ('You', 'not_yet'),
            ], practice: true),
          ),
        );
        await shot(
          'q24-end',
          mode,
          screen: page(
            _quest(
              'Sunday crew',
              [
                ('You', 'done'),
                ('Mia', 'done'),
                ('Sam', 'done'),
                ('Jo', 'done'),
              ],
              status: 'ended',
              streak: 30,
              day: 30,
            ),
          ),
        );
        await shot(
          'q36-join',
          mode,
          screen: JoinQuestView(code: 'k7Pq2XwT9a', preview: join),
        );
        await shot(
          'q31-consent',
          mode,
          screen: JoinQuestView(
            code: 'k7Pq2XwT9a',
            preview: JoinPreviewRes.fromJson({
              ...join.toJson(),
              'quest': join.quest.toJson(),
              'inviter': join.inviter.toJson(),
              'members': [for (final m in join.members!) m.toJson()],
              'canUseStrava': true,
            }),
          ),
          taps: [find.text('Join')],
        );
        await shot(
          'q34-settings',
          mode,
          screen: QuestSettingsView(
            quest: _q(
              _quest(
                'Run club',
                [],
                strava: true,
                cover: 'sport:Run',
                task: 'Run 1 km',
              ),
            ),
          ),
        );
        await shot(
          'q25-today-one',
          mode,
          quests: [_crew],
          habits: [
            {
              ...overviewHabit('h1', 'Walk 20 min'),
              'challengeId': 'sunday-crew',
            },
            overviewHabit('h2', 'Read 10 pages', versionId: 'v2'),
          ],
        );
        await shot(
          'q26-today-many',
          mode,
          quests: [_crew, _club, _worms],
          habits: [
            {
              ...overviewHabit('h1', 'Walk 20 min'),
              'challengeId': 'sunday-crew',
            },
            {
              ...overviewHabit('h3', 'Run 1 km', versionId: 'v3'),
              'challengeId': 'run-club',
            },
            {
              ...overviewHabit(
                'h4',
                'Read 10 min',
                versionId: 'v4',
                status: 'succeeded',
              ),
              'challengeId': 'book-worms',
            },
            overviewHabit('h2', 'Write in journal', versionId: 'v2'),
          ],
        );
      }
    },
  );
}
