import 'package:alcohol_neon/features/habit/habit_draft.dart';
import 'package:alcohol_neon/features/habit/time_panel.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';

TimeOfDay t(int h, int m) => TimeOfDay(hour: h, minute: m);

String clock(TimeOfDay t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

Future<void> pumpPanel(
  WidgetTester tester,
  Widget panel, {
  bool h24 = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: h24),
        child: child!,
      ),
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: panel),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

SemanticsNode wheel(WidgetTester tester, String label) =>
    find.semantics.byLabel(label).evaluate().single;

void main() {
  group('leadFromClocks', () {
    test('an exact supported gap is a lead', () {
      expect(leadFromClocks(t(7, 0), t(6, 45)), 15);
      expect(leadFromClocks(t(8, 0), t(7, 45)), 15);
      expect(leadFromClocks(t(0, 10), t(0, 5)), 5);
      expect(leadFromClocks(t(7, 0), t(7, 0)), 0);
      expect(leadFromClocks(t(7, 0), t(6, 0)), 60);
    });

    test('anything else stays a fixed time', () {
      // A 20-minute gap is not rounded to 15 or 30.
      expect(leadFromClocks(t(7, 0), t(6, 40)), isNull);
      // A reminder after the habit, or one that would wrap past midnight.
      expect(leadFromClocks(t(7, 0), t(7, 15)), isNull);
      expect(leadFromClocks(t(0, 5), t(23, 50)), isNull);
      expect(leadFromClocks(null, t(6, 45)), isNull);
      expect(leadFromClocks(t(7, 0), null), isNull);
      expect(leadFromClocks(null, null), isNull);
    });
  });

  test('reminderSummary reads off, a lead or a fixed time', () {
    String s(TimeOfDay? habit, TimeOfDay? reminder, int? lead) =>
        reminderSummary(
          habitTime: habit,
          reminder: reminder,
          lead: lead,
          clock: clock,
        );
    expect(s(t(7, 0), null, null), 'Off');
    expect(s(null, null, null), 'Off');
    expect(s(t(7, 0), t(7, 0), 0), 'At habit time · 7:00');
    expect(s(t(7, 0), t(6, 45), 15), '15 min before · 6:45');
    // A lead follows the habit time, not a stale reminder clock.
    expect(s(t(8, 0), t(6, 45), 15), '15 min before · 7:45');
    expect(s(t(7, 0), t(6, 30), null), 'Fixed · 6:30');
    expect(s(null, t(6, 30), null), 'Fixed · 6:30');
  });

  group('followHabitTime', () {
    test('a lead moves with the habit time', () {
      final r = followHabitTime(t(8, 0), reminder: t(6, 45), lead: 15);
      expect(r.reminder, t(7, 45));
      expect(r.lead, 15);
      expect(r.notice, isNull);
    });

    test('Anytime turns a lead off', () {
      final r = followHabitTime(null, reminder: t(6, 45), lead: 15);
      expect(r.reminder, isNull);
      expect(r.lead, isNull);
      expect(r.notice, 'Reminder off. You can set a fixed time.');
    });

    test('a lead that would fall on yesterday turns off', () {
      final r = followHabitTime(t(0, 10), reminder: t(6, 45), lead: 15);
      expect(r.reminder, isNull);
      expect(r.lead, isNull);
      expect(
        r.notice,
        'Reminder off. Choose a shorter lead time to stay on the same day.',
      );
      expect(
        followHabitTime(t(0, 15), reminder: null, lead: 15).reminder,
        t(0, 0),
      );
    });

    test('a fixed reminder stays put unless its new gap is a lead, and off '
        'stays off', () {
      final fixed = followHabitTime(t(8, 0), reminder: t(6, 40), lead: null);
      expect(fixed.reminder, t(6, 40));
      expect(fixed.lead, isNull);
      expect(fixed.notice, fixedReminderNotice);
      // Anytime gets 7:00 with a 6:45 reminder: exactly 15 min before.
      final follows = followHabitTime(t(7, 0), reminder: t(6, 45), lead: null);
      expect(follows.reminder, t(6, 45));
      expect(follows.lead, 15);
      expect(
        follows.notice,
        'Reminder now follows your habit: 15 min before · 6:45',
      );
      expect(
        followHabitTime(null, reminder: t(6, 40), lead: null).reminder,
        t(6, 40),
      );
      expect(
        followHabitTime(t(8, 0), reminder: null, lead: null).reminder,
        isNull,
      );
    });
  });

  group('HabitTimePanel', () {
    testWidgets('a 12-hour phone gets an AM or PM wheel; Done returns the '
        'wheels', (tester) async {
      final semantics = tester.ensureSemantics();
      TimeOfDay? done;
      var calls = 0;
      await pumpPanel(
        tester,
        HabitTimePanel(
          value: null,
          hasLead: false,
          onDone: (v) {
            calls++;
            done = v;
          },
          onCancel: () {},
        ),
      );
      // No time yet starts at 7:00 AM.
      expect(wheel(tester, 'Hour').value, '7');
      expect(wheel(tester, 'Minute').value, '00');
      expect(wheel(tester, 'AM or PM').value, 'AM');
      expect(find.text('7:00 AM'), findsOneWidget);
      expect(find.text('Anytime turns off the lead reminder.'), findsNothing);

      tester.semantics.increase(find.semantics.byLabel('Hour'));
      tester.semantics.increase(find.semantics.byLabel('Minute'));
      tester.semantics.increase(find.semantics.byLabel('Minute'));
      tester.semantics.increase(find.semantics.byLabel('AM or PM'));
      await tester.pumpAndSettle();
      expect(wheel(tester, 'Hour').value, '8');
      expect(find.text('8:02 PM'), findsOneWidget);

      await tester.tap(find.text('Done'));
      expect(calls, 1);
      expect(done, t(20, 2));
      semantics.dispose();
    });

    testWidgets('a 24-hour phone shows 00 to 23 and no AM or PM', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      TimeOfDay? done;
      await pumpPanel(
        tester,
        HabitTimePanel(
          value: t(23, 0),
          hasLead: false,
          onDone: (v) => done = v,
          onCancel: () {},
        ),
        h24: true,
      );
      expect(find.semantics.byLabel('AM or PM'), findsNothing);
      expect(find.text('AM'), findsNothing);
      final hour = wheel(tester, 'Hour');
      expect(hour.value, '23');
      // 23 is the last hour.
      expect(hour.increasedValue, isEmpty);
      tester.semantics.decrease(find.semantics.byLabel('Hour'));
      await tester.pumpAndSettle();
      expect(find.text('22:00'), findsOneWidget);
      // Scrolling the minute wheel up 2 items picks 02.
      await tester.drag(
        find.byType(ListWheelScrollView).at(1),
        const Offset(0, -96),
      );
      await tester.pumpAndSettle();
      expect(find.text('22:02'), findsOneWidget);
      await tester.tap(find.text('Done'));
      expect(done, t(22, 2));
      semantics.dispose();
    });

    testWidgets('Anytime returns null and Cancel returns nothing', (
      tester,
    ) async {
      final done = <TimeOfDay?>[];
      var cancelled = 0;
      await pumpPanel(
        tester,
        HabitTimePanel(
          value: t(7, 0),
          hasLead: true,
          onDone: done.add,
          onCancel: () => cancelled++,
        ),
      );
      expect(find.text('Anytime turns off the lead reminder.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      expect(cancelled, 1);
      expect(done, isEmpty);
      await tester.tap(find.text('Anytime'));
      expect(done, [null]);
    });
  });

  group('ReminderPanel', () {
    testWidgets('at 00:10 the lead wheel offers only same-day choices', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final done = <(int?, TimeOfDay?)>[];
      await pumpPanel(
        tester,
        ReminderPanel(
          habitTime: t(0, 10),
          reminder: null,
          lead: null,
          onDone: ({int? lead, TimeOfDay? at}) => done.add((lead, at)),
          onCancel: () {},
        ),
      );
      expect(find.text('No reminder will be sent.'), findsOneWidget);
      await tester.tap(find.text('Remind me'));
      await tester.pumpAndSettle();
      expect(find.text('On'), findsOneWidget);

      final leads = tester.widget<ListWheelScrollView>(
        find.byType(ListWheelScrollView),
      );
      expect(leads.childDelegate.estimatedChildCount, 2);
      expect(find.semantics.byLabel('Hour'), findsNothing);
      expect(wheel(tester, 'Minutes before').value, 'At habit time');
      tester.semantics.increase(find.semantics.byLabel('Minutes before'));
      await tester.pumpAndSettle();
      final node = wheel(tester, 'Minutes before');
      expect(node.value, '5 min before');
      expect(node.increasedValue, isEmpty);
      expect(find.text('Reminder at 12:05 AM'), findsOneWidget);
      expect(
        find.text(
          'Follows your habit time. Only same-day reminders are shown.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Done'));
      expect(done, [(5, null)]);
      semantics.dispose();
    });

    testWidgets('an exact saved gap starts the lead wheel there', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final done = <(int?, TimeOfDay?)>[];
      await pumpPanel(
        tester,
        ReminderPanel(
          habitTime: t(7, 0),
          reminder: t(6, 30),
          lead: null,
          onDone: ({int? lead, TimeOfDay? at}) => done.add((lead, at)),
          onCancel: () {},
        ),
      );
      expect(wheel(tester, 'Minutes before').value, '30 min before');
      expect(find.text('Reminder at 6:30 AM'), findsOneWidget);
      await tester.tap(find.text('Done'));
      expect(done, [(30, null)]);
      semantics.dispose();
    });

    testWidgets('Off returns both null', (tester) async {
      final done = <(int?, TimeOfDay?)>[];
      await pumpPanel(
        tester,
        ReminderPanel(
          habitTime: t(7, 0),
          reminder: t(6, 45),
          lead: 15,
          onDone: ({int? lead, TimeOfDay? at}) => done.add((lead, at)),
          onCancel: () {},
        ),
      );
      expect(find.text('15 min before'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('No reminder will be sent.'), findsOneWidget);
      await tester.tap(find.text('Done'));
      expect(done, [(null, null)]);
    });

    testWidgets('an Anytime habit picks a fixed time', (tester) async {
      final semantics = tester.ensureSemantics();
      final done = <(int?, TimeOfDay?)>[];
      await pumpPanel(
        tester,
        ReminderPanel(
          habitTime: null,
          reminder: t(6, 30),
          lead: null,
          onDone: ({int? lead, TimeOfDay? at}) => done.add((lead, at)),
          onCancel: () {},
        ),
      );
      expect(
        find.text('Anytime has no start time. Pick a fixed reminder.'),
        findsOneWidget,
      );
      expect(find.semantics.byLabel('Minutes before'), findsNothing);
      expect(wheel(tester, 'Hour').value, '6');
      expect(wheel(tester, 'Minute').value, '30');
      tester.semantics.increase(find.semantics.byLabel('Hour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      expect(done, [(null, t(7, 30))]);
      semantics.dispose();
    });
  });
}
