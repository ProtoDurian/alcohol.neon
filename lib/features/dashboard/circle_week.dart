import 'package:flutter/material.dart';

import '../../theme/glass.dart';
import 'day_sheet.dart' show SheetInk;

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

/// What a screen reader says for one friend, here and in the day sheet.
String circleFriendLabel(CircleMember f) => f.rest
    ? '${f.name}, nothing due today'
    : '${f.name}, ${f.percent.clamp(0, 100)} percent done today';

/// Friends in Today's faces order: furthest first (done friends lead),
/// then not yet, then rest day. Ties keep zinc's order. The day sheet
/// keeps [circleOrder].
List<CircleMember> facesOrder(Iterable<CircleMember> friends) {
  int group(CircleMember m) => m.rest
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

/// How much of a face's ring is drawn: 1 to 99 percent stays between 8% and
/// 92%, so almost done never looks done and a start always shows.
double ringValue(int percent) => percent <= 0
    ? 0
    : percent >= 100
    ? 1
    : (percent / 100).clamp(0.08, 0.92);

/// Friends' faces as one button, for the top of Today: it opens the day
/// sheet at the circle. No friends, or none yet (zinc hasn't answered),
/// shows nothing: a dashed "+" here read as Add habit. Inviting lives in
/// the Friends tab and the day sheet.
class CircleFaces extends StatelessWidget {
  final List<CircleMember>? friends;
  final VoidCallback onTap;
  const CircleFaces({super.key, required this.friends, required this.onTap});

  /// Up to this many friends show; more show one fewer and "+N".
  static const _max = 4;

  @override
  Widget build(BuildContext context) {
    final friends = this.friends;
    if (friends == null || friends.isEmpty) return const SizedBox.shrink();
    final ordered = facesOrder(friends);
    final shown = ordered.length > _max
        ? ordered.take(_max - 1).toList()
        : ordered;
    final more = ordered.length - shown.length;
    final n = friends.length;
    final label = [
      'Your circle: $n friend${n == 1 ? '' : 's'}. '
          '${shown.map(circleFriendLabel).join('; ')}',
      if (more > 0) 'and $more more',
    ].join('; ');
    return _Tap(label: label, onTap: onTap, child: _Faces(shown, more));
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

/// Friends' faces side by side, each ringed with how far it is today, then
/// "+N".
class _Faces extends StatelessWidget {
  final List<CircleMember> shown;
  final int more;
  const _Faces(this.shown, this.more);

  static const _size = 26.0, _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, f) in shown.indexed) ...[
          if (i > 0) const SizedBox(width: _gap),
          // Keyed by name, so a ring animates with its friend on reorder.
          _Face(f, key: ValueKey(f.name)),
        ],
        if (more > 0) ...[
          const SizedBox(width: 4),
          Text(
            '+$more',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: ink.mut,
            ),
          ),
        ],
      ],
    );
  }
}

class _Face extends StatelessWidget {
  final CircleMember friend;
  const _Face(this.friend, {super.key});

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    final f = friend;
    final letter = Text(
      f.name.isEmpty ? '?' : f.name.characters.first.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        height: 1,
        fontWeight: FontWeight.w700,
        color: f.rest ? ink.mut : ink.ink,
      ),
    );
    const size = _Faces._size;
    if (f.rest) {
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _Dashes(ink.dash),
          child: Center(child: letter),
        ),
      );
    }
    final accent = GlassTokens.of(context).accent;
    final glass = ink.paper.glass;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: f.percent >= 100 ? ink.pop : glass,
      ),
      child: ProgressRing(
        value: ringValue(f.percent),
        size: size,
        stroke: 2.5,
        track: Color.alphaBlend(accent.withValues(alpha: 0.35), glass),
        child: letter,
      ),
    );
  }
}

/// A rest day's ring: 10 even dashes.
class _Dashes extends CustomPainter {
  final Color color;
  const _Dashes(this.color);

  static const _n = 10, _stroke = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..color = color;
    const step = 6.2832 / _n;
    // 4.46 of each 7.69 along the ring, as the mockup draws it.
    for (var i = 0; i < _n; i++) {
      canvas.drawArc(rect, -1.5708 + i * step, step * 0.58, false, paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}
