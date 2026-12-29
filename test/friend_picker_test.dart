import 'dart:ui' show CheckedState;

import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/data/friend_repository.dart';
import 'package:alcohol_neon/features/friends/friend_watcher_sheet.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// [n] friends named f01, f02, … with ids u01, u02, ….
List<FriendRes> friends(int n) => [
  for (var i = 1; i <= n; i++)
    FriendRes(
      userId: 'u${i.toString().padLeft(2, '0')}',
      username: 'f${i.toString().padLeft(2, '0')}',
    ),
];

Future<Result<List<FriendRes>>> Function() loads(List<FriendRes> list) =>
    () async => Ok(list);

/// The last value passed to onDone, and whether Cancel was tapped.
class Outcome {
  List<FriendRes>? done;
  bool cancelled = false;
}

Future<Outcome> pumpPicker(
  WidgetTester tester, {
  required Future<Result<List<FriendRes>>> Function() load,
  Set<String> initial = const {},
  VoidCallback? onInvite,
}) async {
  final out = Outcome();
  // Tall enough that all 25 rows are built, inside a bounded height.
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 2300),
            child: FriendPicker(
              load: load,
              initial: initial,
              onDone: (v) => out.done = v,
              onCancel: () => out.cancelled = true,
              onInvite: onInvite,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return out;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> search(WidgetTester tester, String q) async {
  await tester.enterText(find.byType(TextField), q);
  await tester.pumpAndSettle();
}

bool isChecked(WidgetTester tester, String name) =>
    tester
        .getSemantics(find.bySemanticsLabel(name))
        .getSemanticsData()
        .flagsCollection
        .isChecked ==
    CheckedState.isTrue;

void main() {
  group('friendsSummary', () {
    test('0, 1, 2, 3, 4 and 20 names', () {
      expect(friendsSummary(const []), 'None');
      expect(friendsSummary(const ['Sam']), 'Tell Sam');
      expect(friendsSummary(const ['Sam', 'Bea']), 'Tell Sam and 1 more');
      expect(
        friendsSummary(const ['Bea', 'Sam', 'Eli']),
        'Tell Bea and 2 more',
      );
      expect(friendsSummary(const ['a', 'b', 'c', 'd']), 'Tell 4 friends');
      expect(
        friendsSummary([for (final f in friends(20)) f.username]),
        'Tell 20 friends',
      );
    });
  });

  group('FriendPicker', () {
    testWidgets('with 25 friends, Select all is hidden and the cap line '
        'shows', (tester) async {
      await pumpPicker(tester, load: loads(friends(25)));
      expect(find.text('Friends'), findsOneWidget);
      expect(
        find.text('Picked friends get a message if you miss this habit.'),
        findsOneWidget,
      );
      expect(find.text('0 of 20 selected'), findsOneWidget);
      expect(find.text('Select all'), findsNothing);
      expect(
        find.text('Pick up to 20. Search to select a smaller group.'),
        findsOneWidget,
      );
      expect(find.text('Clear all'), findsNothing);

      // A search small enough to fit offers to select the results.
      await search(tester, 'f1');
      expect(find.text('Select results'), findsOneWidget);
      expect(
        find.text('Pick up to 20. Search to select a smaller group.'),
        findsNothing,
      );
      await tapText(tester, 'Select results');
      expect(find.text('10 of 20 selected'), findsOneWidget);
    });

    testWidgets('picking 20 shows the limit and a 21st cannot be picked', (
      tester,
    ) async {
      final out = await pumpPicker(tester, load: loads(friends(25)));
      for (var i = 1; i <= 20; i++) {
        await tapText(tester, 'f${i.toString().padLeft(2, '0')}');
      }
      expect(find.text('20 of 20 selected'), findsOneWidget);
      expect(
        find.text('20 is the limit. Deselect someone to add another.'),
        findsOneWidget,
      );
      expect(
        find.text('Pick up to 20. Search to select a smaller group.'),
        findsNothing,
      );

      await tapText(tester, 'f21');
      expect(find.text('20 of 20 selected'), findsOneWidget);
      expect(isChecked(tester, 'f21'), isFalse);

      // Deselecting one frees a place.
      await tapText(tester, 'f01');
      await tapText(tester, 'f21');
      expect(isChecked(tester, 'f21'), isTrue);
      await tapText(tester, 'Done');
      expect(out.done, hasLength(20));
      expect(out.done!.last.userId, 'u21');
    });

    testWidgets('search keeps picks', (tester) async {
      final out = await pumpPicker(tester, load: loads(friends(5)));
      await tapText(tester, 'f01');
      await tapText(tester, 'f02');
      await search(tester, '05');
      expect(find.text('f01'), findsNothing);
      expect(find.text('2 of 20 selected'), findsOneWidget);
      await tapText(tester, 'f05');
      await search(tester, 'zzz');
      expect(find.text('No matches.'), findsOneWidget);
      await search(tester, '');
      expect(isChecked(tester, 'f01'), isTrue);
      expect(isChecked(tester, 'f03'), isFalse);
      await tapText(tester, 'Done');
      expect([for (final f in out.done!) f.username], ['f01', 'f02', 'f05']);
    });

    testWidgets('Selected shows only the picks', (tester) async {
      await pumpPicker(tester, load: loads(friends(5)), initial: {'u04'});
      await tapText(tester, 'f02');
      await tapText(tester, 'Selected');
      expect(find.text('f02'), findsOneWidget);
      expect(find.text('f04'), findsOneWidget);
      expect(find.text('f01'), findsNothing);
      expect(find.text('f03'), findsNothing);
      expect(find.text('All friends'), findsOneWidget);
      await tapText(tester, 'All friends');
      expect(find.text('f01'), findsOneWidget);
      expect(find.text('Selected'), findsOneWidget);
    });

    testWidgets('Clear all while searching clears hidden picks too', (
      tester,
    ) async {
      final out = await pumpPicker(tester, load: loads(friends(5)));
      await tapText(tester, 'f01');
      await tapText(tester, 'f02');
      await search(tester, 'f02');
      await tapText(tester, 'Clear all');
      expect(find.text('0 of 20 selected'), findsOneWidget);
      expect(find.text('Clear all'), findsNothing);
      await search(tester, '');
      expect(isChecked(tester, 'f01'), isFalse);
      // Nothing picked and nothing before: Done is off.
      await tapText(tester, 'Done');
      expect(out.done, isNull);
    });

    testWidgets('Done with none picked turns friends off when the habit had '
        'them', (tester) async {
      final out = await pumpPicker(
        tester,
        load: loads(friends(3)),
        initial: {'u01'},
      );
      expect(isChecked(tester, 'f01'), isTrue);
      await tapText(tester, 'f01');
      await tapText(tester, 'Done');
      expect(out.done, isEmpty);
    });

    testWidgets('a failed load shows Try again, not Add friends first', (
      tester,
    ) async {
      var calls = 0;
      await pumpPicker(
        tester,
        load: () async {
          calls++;
          return calls == 1
              ? const Err(
                  Problem(type: 'about:blank', title: 'Offline', status: 503),
                )
              : Ok(friends(2));
        },
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Add friends first'), findsNothing);
      await tapText(tester, 'Try again');
      expect(find.text('f01'), findsOneWidget);
      expect(calls, 2);
    });

    testWidgets('no friends asks to add friends first, with Invite', (
      tester,
    ) async {
      var invited = 0;
      await pumpPicker(
        tester,
        load: loads(const []),
        onInvite: () => invited++,
      );
      expect(find.text('Add friends first'), findsOneWidget);
      expect(find.text('No matches.'), findsNothing);
      await tapText(tester, 'Invite');
      expect(invited, 1);
    });
  });

  group('pickFriendWatchers', () {
    /// Opens the sheet and returns a getter for its result.
    Future<List<FriendRes>? Function()> open(
      WidgetTester tester,
      Set<String> initial,
    ) async {
      List<FriendRes>? result = const [FriendRes(userId: 'x', username: 'x')];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async => result = await pickFriendWatchers(
                  context,
                  load: loads(friends(3)),
                  initial: initial,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return () => result;
    }

    testWidgets('Cancel returns null', (tester) async {
      final result = await open(tester, {'u01'});
      await tapText(tester, 'Cancel');
      expect(find.text('Friends'), findsNothing);
      expect(result(), isNull);
    });

    testWidgets('Remove returns [] and shows only when friends were set', (
      tester,
    ) async {
      final result = await open(tester, {'u01'});
      expect(find.text('Remove friends from habit'), findsOneWidget);
      await tapText(tester, 'Remove friends from habit');
      expect(result(), isNotNull);
      expect(result(), isEmpty);
    });

    testWidgets('no Remove for a habit without friends; Done returns the '
        'picks', (tester) async {
      final result = await open(tester, const {});
      expect(find.text('Remove friends from habit'), findsNothing);
      await tapText(tester, 'f02');
      await tapText(tester, 'Done');
      expect([for (final f in result()!) f.userId], ['u02']);
    });
  });
}
