import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/glass.dart';

/// One ring in "Your circle today": the user or a friend.
class CircleMember {
  final String name;

  /// Percent of today's habits done, 0 to 100.
  final int percent;
  final bool me;

  /// Nothing due today (zinc's scheduledCount 0).
  final bool rest;
  const CircleMember(
    this.name,
    this.percent, {
    this.me = false,
    this.rest = false,
  });
}

/// The line under the rings, such as "Jim finished everything." or "You and
/// Jim finished everything today. Ana is halfway."
String circleHeadline(List<CircleMember> members) {
  String who(CircleMember m) => m.me ? 'You' : m.name;
  String names(List<CircleMember> ms) => switch (ms.length) {
    1 => who(ms.single),
    2 => '${who(ms[0])} and ${who(ms[1])}',
    _ => '${ms.take(ms.length - 1).map(who).join(', ')} and ${who(ms.last)}',
  };
  final finished = [
    ...members.where((m) => m.me && m.percent >= 100),
    ...members.where((m) => !m.me && m.percent >= 100),
  ];
  final friends = members.where((m) => !m.me).toList();
  final halfway = friends
      .where((m) => m.percent >= 50 && m.percent < 100)
      .toList();
  final parts = [
    if (finished.isNotEmpty)
      '${names(finished)} finished everything'
          '${finished.any((m) => m.me) ? ' today' : ''}.',
    if (halfway.isNotEmpty)
      '${names(halfway)} ${halfway.length == 1 ? 'is' : 'are'} halfway.',
  ];
  if (parts.isNotEmpty) return parts.join(' ');
  if (members.every((m) => m.rest)) return 'Nothing due today. A rest day.';
  return friends.any((m) => m.percent > 0)
      ? 'Your circle is getting started.'
      : 'Nobody has started yet today.';
}

/// "Your circle today": a ring for the user and each friend. With no
/// friends, the user's ring and a dashed Invite circle.
class CircleCard extends StatelessWidget {
  final CircleMember me;

  /// Null until zinc answers (or when it failed): only the user's ring, and
  /// no Invite, since they may have friends.
  final List<CircleMember>? friends;
  final VoidCallback onInvite;
  const CircleCard({
    super.key,
    required this.me,
    required this.friends,
    required this.onInvite,
  });

  static const colors = [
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
    final mine = theme.brightness == Brightness.dark
        ? AppColors.moneyDark
        : AppColors.money;
    final friends = this.friends;
    final rings = [
      _Ring(member: me, color: mine),
      for (final (i, f) in (friends ?? const <CircleMember>[]).indexed)
        _Ring(member: f, color: colors[i % colors.length]),
    ];
    return Glass(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your circle today',
            style: theme.textTheme.labelLarge?.copyWith(
              color: t.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          if (friends == null)
            Row(children: [rings.single])
          else if (friends.isEmpty)
            Row(
              children: [
                rings.single,
                const SizedBox(width: 12),
                _InviteRing(onTap: onInvite),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Habits stick better with a friend watching. Invite one '
                    'to see each other’s day.',
                    style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
                  ),
                ),
              ],
            )
          else ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final r in rings)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: r,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              circleHeadline([me, ...friends]),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  final CircleMember member;
  final Color color;
  const _Ring({required this.member, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final name = member.me ? 'You' : member.name;
    final p = member.percent.clamp(0, 100);
    return Semantics(
      label: member.rest
          ? '$name, nothing due today'
          : '$name, $p percent done today',
      excludeSemantics: true,
      child: SizedBox(
        width: 56,
        child: Column(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: p / 100),
              duration: GlassMotion.of(context, GlassMotion.slow),
              curve: GlassMotion.curve,
              builder: (context, v, _) => CustomPaint(
                painter: _RingPainter(v, color, t.track),
                child: SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: Text(
                      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium,
            ),
            Text(
              member.rest ? 'Rest' : '$p%',
              style: theme.textTheme.labelSmall?.copyWith(color: t.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  final Color track;
  const _RingPainter(this.value, this.color, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0, 1),
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

class _InviteRing extends StatelessWidget {
  final VoidCallback onTap;
  const _InviteRing({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return Semantics(
      button: true,
      label: 'Invite a friend',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: SizedBox(
          width: 56,
          child: Column(
            children: [
              CustomPaint(
                painter: _DashedCircle(t.muted),
                child: SizedBox.square(
                  dimension: 44,
                  child: Icon(
                    Icons.person_add_alt_1_rounded,
                    size: 20,
                    color: t.muted,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text('Invite', style: theme.textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedCircle extends CustomPainter {
  final Color color;
  const _DashedCircle(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    const dashes = 16;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        rect,
        i * 2 * math.pi / dashes,
        math.pi / dashes,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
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

/// "Perfect week": 7 blocks Sunday to Saturday, the freeze count and one line.
class PerfectWeekCard extends StatelessWidget {
  final List<WeekDayState> days;

  /// Today's index in [days], Sunday 0.
  final int today;

  /// "2 of 3 freezes", or null to show none (Free, or not loaded).
  final String? freezes;

  /// zinc's earnsThisWeek.
  final bool earns;
  const PerfectWeekCard({
    super.key,
    required this.days,
    required this.today,
    required this.freezes,
    required this.earns,
  });

  static const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  static const _names = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final green = dark ? AppColors.moneyDark : AppColors.money;
    final ice = dark ? AppColors.freezeDark : AppColors.freeze;
    final duration = GlassMotion.of(context, GlassMotion.fast);
    return Glass(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Perfect week',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (freezes case final f?) ...[
                Icon(Icons.ac_unit_rounded, size: 14, color: ice),
                const SizedBox(width: 4),
                Text(
                  f,
                  style: theme.textTheme.labelMedium?.copyWith(color: t.muted),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            perfectWeekLine(days, today: today, earns: earns),
            style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final (i, d) in days.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    label:
                        '${_names[i]}${i == today ? ', today' : ''}: '
                        '${switch (d) {
                          WeekDayState.perfect => 'perfect',
                          WeekDayState.notPerfect => 'not perfect',
                          WeekDayState.pending => i == today ? 'still open' : 'not yet',
                          WeekDayState.rest => 'nothing scheduled',
                        }}',
                    excludeSemantics: true,
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: duration,
                          height: 18,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(7),
                            color: d == WeekDayState.perfect
                                ? green
                                : i == today && d == WeekDayState.pending
                                ? Colors.transparent
                                : t.track,
                            border: i == today && d == WeekDayState.pending
                                ? Border.all(color: green, width: 1.5)
                                : null,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _letters[i],
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: t.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Where the day sheet opens: at the top, at "Your circle today", or at
/// "Perfect week".
enum DaySection { top, circle, week }

/// The one card at the top of Today: the day's progress, friends' faces and
/// the week as 7 dots. Tapping the faces or the dots opens the day sheet at
/// that section; the caller makes the rest of the card open it at the top.
class TodaySummary extends StatelessWidget {
  final int done;
  final int scheduled;
  final String title;
  final String subtitle;

  /// Null until zinc answers: no faces, and no Invite either.
  final List<CircleMember>? friends;

  /// zinc's week, Sunday first; null hides the week row.
  final List<WeekDayState>? days;
  final int today;

  /// "2 of 3 freezes", or null to show none.
  final String? freezes;
  final ValueChanged<DaySection> onOpen;

  const TodaySummary({
    super.key,
    required this.done,
    required this.scheduled,
    required this.title,
    required this.subtitle,
    required this.friends,
    required this.days,
    required this.today,
    required this.freezes,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ice = dark ? AppColors.freezeDark : AppColors.freeze;
    final friends = this.friends;
    final days = this.days;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ProgressRing(
              value: scheduled == 0 ? 0 : done / scheduled,
              size: 48,
              stroke: 5,
              child: ExcludeSemantics(
                child: Text(
                  '$done/$scheduled',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                button: true,
                label: '$title. $subtitle',
                hint: 'Opens your day',
                excludeSemantics: true,
                onTap: () => onOpen(DaySection.top),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: t.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (friends != null)
              _Tap(
                label: friends.isEmpty
                    ? 'Invite a friend'
                    : 'Your circle: ${friends.length} '
                          'friend${friends.length == 1 ? '' : 's'}',
                onTap: () => onOpen(DaySection.circle),
                child: _Faces(friends),
              ),
          ],
        ),
        if (days != null && days.length == 7) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, thickness: 0.5, color: t.separator),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Both labels shrink with an ellipsis under large text; the
              // dots and their label get the larger share.
              Flexible(
                flex: 3,
                child: _Tap(
                  label: 'Perfect week: ${_perfectLabel(days)}',
                  onTap: () => onOpen(DaySection.week),
                  child: _Dots(days: days, today: today),
                ),
              ),
              if (freezes case final f?) ...[
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.ac_unit_rounded, size: 13, color: ice),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          f,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: t.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

String _perfectLabel(List<WeekDayState> days) {
  final n = days.where((d) => d == WeekDayState.perfect).length;
  return n == 0 ? 'no perfect days yet' : '$n perfect day${n == 1 ? '' : 's'}';
}

/// A small target inside the card that opens one section.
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

/// Friends' faces, overlapping, each ringed in its circle color. No friends
/// is a dashed "+".
class _Faces extends StatelessWidget {
  final List<CircleMember> friends;
  const _Faces(this.friends);

  static const _size = 26.0, _overlap = 8.0, _max = 4;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    if (friends.isEmpty) {
      return CustomPaint(
        painter: _DashedCircle(t.muted),
        child: SizedBox.square(
          dimension: _size,
          child: Icon(Icons.add_rounded, size: 16, color: t.muted),
        ),
      );
    }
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
                CircleCard.colors[i % CircleCard.colors.length],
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

/// The week as 7 dots, Sunday first: green for a perfect day, a green ring
/// for today while it is open, grey otherwise.
class _Dots extends StatelessWidget {
  final List<WeekDayState> days;
  final int today;
  const _Dots({required this.days, required this.today});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final green = theme.brightness == Brightness.dark
        ? AppColors.moneyDark
        : AppColors.money;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, d) in days.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: d == WeekDayState.perfect
                  ? green
                  : i == today && d == WeekDayState.pending
                  ? Colors.transparent
                  : t.track,
              border: i == today && d == WeekDayState.pending
                  ? Border.all(color: green, width: 1.5)
                  : null,
            ),
          ),
        ],
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            _perfectLabel(days) == 'no perfect days yet'
                ? 'Perfect week'
                : _perfectLabel(days),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: t.muted),
          ),
        ),
      ],
    );
  }
}

/// The day sheet: "Your circle today" and "Perfect week" in full. It opens
/// scrolled to [at].
class DaySheet extends StatefulWidget {
  final DaySection at;
  final Widget circle;

  /// Null while zinc's week is unknown.
  final Widget? week;
  const DaySheet({
    super.key,
    required this.at,
    required this.circle,
    required this.week,
  });

  @override
  State<DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<DaySheet> {
  final _circle = GlobalKey();
  final _week = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = switch (widget.at) {
        DaySection.top => null,
        DaySection.circle => _circle,
        DaySection.week => _week,
      }?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: GlassMotion.of(context, GlassMotion.fast),
        curve: GlassMotion.curve,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final week = widget.week;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                  'Your day',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              KeyedSubtree(key: _circle, child: widget.circle),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  'Friends see only how many habits you finished, never '
                  'their names or stakes.',
                  style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
                ),
              ),
              if (week != null) ...[
                const SizedBox(height: 16),
                KeyedSubtree(key: _week, child: week),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
