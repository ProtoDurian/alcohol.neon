import 'package:flutter/material.dart';

import '../../theme/glass.dart';

/// One ring in "Your circle today": the user or a friend.
class CircleMember {
  final String name;

  /// Percent of today's habits done, 0 to 100.
  final int percent;
  final bool me;

  /// Nothing due today (zinc's scheduledCount 0).
  final bool rest;

  /// The user's own habits done and counted today, for "3 of 5". Friends
  /// share only a percent.
  final int done, counted;
  const CircleMember(
    this.name,
    this.percent, {
    this.me = false,
    this.rest = false,
    this.done = 0,
    this.counted = 0,
  });
}

/// A day of the perfect week, as zinc reports it. The app never works this
/// out itself, so it matches the weekly freeze job.
enum WeekDayState {
  /// Every due habit done (or on vacation).
  perfect,

  /// A miss, skip or freeze that day.
  notPerfect,

  /// Not settled yet: today still open, or a later day with habits.
  pending,

  /// Nothing scheduled.
  rest;

  static WeekDayState parse(String? s) => switch (s) {
    'perfect' => perfect,
    'not_perfect' => notPerfect,
    'pending' => pending,
    _ => rest,
  };
}

/// The one line under "Perfect week". [today] is today's index, Sunday 0.
/// Without [earns] (zinc's earnsThisWeek: Free, or earning not started) it
/// says nothing about earning a freeze.
String perfectWeekLine(
  List<WeekDayState> days, {
  required int today,
  required bool earns,
}) {
  final perfect = days.where((d) => d == WeekDayState.perfect).length;
  final so = '$perfect perfect day${perfect == 1 ? '' : 's'}';
  if (days.contains(WeekDayState.notPerfect)) {
    return earns
        ? '$so this week. No freeze this week; a new week starts Sunday.'
        : '$so this week. A new week starts Sunday.';
  }
  if (days[today] == WeekDayState.pending) {
    return earns
        ? '$so so far. Finish today to keep the freeze in reach.'
        : '$so so far. Finish today to keep the week perfect.';
  }
  final left = days
      .skip(today + 1)
      .where((d) => d == WeekDayState.pending)
      .length;
  final lead = days[today] == WeekDayState.rest ? 'Rest day.' : 'Day complete.';
  if (left == 0) {
    if (perfect == 0) return 'Nothing due this week.';
    return earns
        ? 'Perfect so far. Your freeze comes when the week ends.'
        : 'Perfect so far. Nothing left this week.';
  }
  final more = perfect == 0
      ? '$left day${left == 1 ? '' : 's'} to go'
      : '$so so far, $left more';
  return earns
      ? '$lead $more to earn a freeze.'
      : '$lead $more for a perfect week.';
}

/// The day sheet's week title: "Perfect week!" once every day with habits
/// is perfect and none is left, else "3 perfect days".
String weekTitle(List<WeekDayState> days) {
  final perfect = days.where((d) => d == WeekDayState.perfect).length;
  final whole =
      perfect > 0 &&
      days.every((d) => d == WeekDayState.perfect || d == WeekDayState.rest);
  if (whole) return 'Perfect week!';
  return '$perfect perfect day${perfect == 1 ? '' : 's'}';
}

/// The day sheet's line under the week. It only promises a freeze when
/// zinc says this week [earns] one and the user's freezes aren't [full].
String weekLine(
  List<WeekDayState> days, {
  required int today,
  required bool earns,
  required bool full,
}) {
  final perfect = days.where((d) => d == WeekDayState.perfect).length;
  if (days.contains(WeekDayState.notPerfect)) {
    return 'A new week starts Sunday.';
  }
  if (days[today] == WeekDayState.pending) {
    return 'Finish today for number\u00a0${perfect + 1}.';
  }
  final left = days
      .skip(today + 1)
      .where((d) => d == WeekDayState.pending)
      .length;
  if (left == 0) {
    if (perfect == 0) return 'Nothing due this week.';
    if (!earns) return 'Every day done.';
    return full
        ? 'Your freezes are full.'
        : 'Your freeze comes when the week ends.';
  }
  return perfectWeekLine(days, today: today, earns: earns && !full);
}

/// Friends in the day sheet's order: still going (furthest first), not
/// yet, all done, rest day. Ties keep zinc's order.
List<CircleMember> circleOrder(Iterable<CircleMember> friends) {
  int group(CircleMember m) => m.rest
      ? 3
      : m.percent >= 100
      ? 2
      : m.percent <= 0
      ? 1
      : 0;
  final list = friends.indexed.toList()
    ..sort((a, b) {
      final g = group(a.$2) - group(b.$2);
      if (g != 0) return g;
      final p = b.$2.percent - a.$2.percent;
      return p != 0 ? p : a.$1 - b.$1;
    });
  return [for (final (_, m) in list) m];
}

/// Where the day sheet opens: at the top, at "Your circle today", or at
/// the week.
enum DaySection { top, circle, week }

/// Friends' faces as one button, for the top of Today: it opens the day
/// sheet at the circle. No friends, or none yet (zinc hasn't answered),
/// shows nothing: a dashed "+" here read as Add habit. Inviting lives in
/// the Friends tab and the day sheet.
class CircleFaces extends StatelessWidget {
  final List<CircleMember>? friends;
  final VoidCallback onTap;
  const CircleFaces({super.key, required this.friends, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final friends = this.friends;
    if (friends == null || friends.isEmpty) return const SizedBox.shrink();
    return _Tap(
      label:
          'Your circle: ${friends.length} '
          'friend${friends.length == 1 ? '' : 's'}',
      onTap: onTap,
      child: _Faces(friends),
    );
  }
}

/// A small target that opens one section of the day sheet.
class _Tap extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Widget child;
  const _Tap({required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(4), child: child),
    ),
  );
}

/// Friends' faces, overlapping, each ringed in its circle color.
class _Faces extends StatelessWidget {
  final List<CircleMember> friends;
  const _Faces(this.friends);

  static const _size = 26.0, _overlap = 8.0, _max = 4;

  static const _colors = [
    Color(0xFFFB923C),
    Color(0xFFA855F7),
    Color(0xFF60A5FA),
    Color(0xFFEC4899),
    Color(0xFF2DD4BF),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final shown = friends.take(_max).toList();
    final more = friends.length - shown.length;
    final count = shown.length + (more > 0 ? 1 : 0);
    Widget face(Widget child, Color ring) => Container(
      width: _size,
      height: _size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.brightness == Brightness.dark
            ? const Color(0xFF2C2C2E)
            : Colors.white,
        border: Border.all(color: ring, width: 2),
      ),
      child: child,
    );
    return SizedBox(
      width: _size + (count - 1) * (_size - _overlap),
      height: _size,
      child: Stack(
        children: [
          for (final (i, f) in shown.indexed)
            Positioned(
              left: i * (_size - _overlap),
              child: face(
                Text(
                  f.name.isEmpty ? '?' : f.name.characters.first.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _colors[i % _colors.length],
              ),
            ),
          if (more > 0)
            Positioned(
              left: shown.length * (_size - _overlap),
              child: face(
                Text(
                  '+$more',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                ),
                t.track,
              ),
            ),
        ],
      ),
    );
  }
}
