import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/stakes_feature.dart';
import '../../theme/colour_setting.dart';
import '../../widgets/paper_button.dart';
import '../../widgets/wisp.dart';
import '../subscription/plan_looks.dart' show HandTick;
import '../visit/visit_card.dart' show visitButterfly;
import 'circle_week.dart';
import 'circle_week_controller.dart' show PerfectWeek;

/// The paper sheets' colours (day and visit): the Sky paper plus the few shades the approved
/// look adds (muted text, dashes, the flat header of a missed day).
class SheetInk {
  final Paper paper;
  final bool dark;
  const SheetInk(this.paper, this.dark);

  static SheetInk of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SheetInk(
      Theme.of(context).extension<Paper>() ??
          (dark ? Paper.skyDark : Paper.skyLight),
      dark,
    );
  }

  Color get ink => paper.ink;
  Color get pop => paper.pop;
  Color get link => paper.link;
  Color get mut => dark ? const Color(0xFFDDD3C8) : const Color(0xFF6F5747);
  Color get acc => dark ? const Color(0xFF85CAFF) : const Color(0xFF416078);
  Color get onAcc => dark ? const Color(0xFF132F45) : Colors.white;
  Color get sep => dark ? const Color(0x29FFFFFF) : const Color(0x333C3C43);
  Color get dash => dark ? const Color(0xFF8D8898) : const Color(0xFFA8937F);
  Color get rim => dark ? const Color(0x26FFFFFF) : Colors.white;
  Color get flat => dark ? const Color(0xFF2D2D3E) : const Color(0xFFF3E8D4);

  /// The pages under a calendar page, and its binder tabs.
  Color get under => dark ? const Color(0xFF454558) : const Color(0xFFF1E6D0);
  Color get edge => dark ? const Color(0xFF20202E) : const Color(0xFFDCCFB6);

  List<BoxShadow> get card => dark
      ? const [
          BoxShadow(
            color: Color(0x45000000),
            offset: Offset(0, 1),
            blurRadius: 3,
          ),
          BoxShadow(
            color: Color(0x99000000),
            offset: Offset(0, 6),
            blurRadius: 16,
            spreadRadius: -8,
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x1414304A),
            offset: Offset(0, 1),
            blurRadius: 3,
          ),
          BoxShadow(
            color: Color(0x3814304A),
            offset: Offset(0, 5),
            blurRadius: 16,
            spreadRadius: -8,
          ),
        ];

  List<BoxShadow> get low => dark
      ? const [
          BoxShadow(
            color: Color(0x80000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Color(0xB3000000),
            offset: Offset(0, 6),
            blurRadius: 14,
            spreadRadius: -5,
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x2414304A),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Color(0x5214304A),
            offset: Offset(0, 5),
            blurRadius: 12,
            spreadRadius: -5,
          ),
        ];

  List<BoxShadow> get lift => dark
      ? const [
          BoxShadow(
            color: Color(0x99000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Color(0xCC000000),
            offset: Offset(0, 12),
            blurRadius: 24,
            spreadRadius: -8,
          ),
          BoxShadow(color: Color(0x2EB3E3FF), blurRadius: 26, spreadRadius: -2),
        ]
      : const [
          BoxShadow(
            color: Color(0x2614304A),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Color(0x8014304A),
            offset: Offset(0, 10),
            blurRadius: 24,
            spreadRadius: -10,
          ),
          BoxShadow(
            color: Color(0x2E14304A),
            offset: Offset(0, 6),
            blurRadius: 12,
            spreadRadius: -4,
          ),
        ];
}

/// Wisp's handwriting, as the mockup sets it.
TextStyle sheetHand(double size, {Color? color}) => TextStyle(
  fontFamily: 'Gaegu',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: 1.08,
  letterSpacing: 0,
  wordSpacing: -0.17 * size,
  color: color,
);

const sheetGrain = DecorationImage(
  image: AssetImage('assets/brand/grain.png'),
  repeat: ImageRepeat.repeat,
);

/// A piece of paper: a fill, a shadow, a faint grain, a light rim on top,
/// or a dashed outline instead of a fill.
class _Box extends StatelessWidget {
  final BorderRadius radius;
  final Color? color;
  final List<BoxShadow> shadow;
  final bool rim;
  final bool grain;
  final Color? dashed;
  final double? width, height;
  final EdgeInsetsGeometry padding;

  /// Painted over the paper and under [child], such as the sky fill.
  final Widget? under;
  final Widget? child;
  const _Box({
    required this.radius,
    this.color,
    this.shadow = const [],
    this.rim = false,
    this.grain = false,
    this.dashed,
    this.width,
    this.height,
    this.padding = EdgeInsets.zero,
    this.under,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        boxShadow: shadow,
      ),
      foregroundDecoration: null,
      child: CustomPaint(
        foregroundPainter: rim || dashed != null
            ? _Edge(radius, rim: rim ? ink.rim : null, dash: dashed)
            : null,
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              if (grain)
                const Positioned.fill(
                  child: Opacity(
                    opacity: 0.4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(image: sheetGrain),
                    ),
                  ),
                ),
              if (under case final u?) Positioned.fill(child: u),
              Padding(padding: padding, child: child ?? const SizedBox()),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 1 px light rim along a card's top edge, or a dashed outline.
class _Edge extends CustomPainter {
  final BorderRadius radius;
  final Color? rim, dash;
  static const width = 1.5;
  const _Edge(this.radius, {this.rim, this.dash});

  @override
  void paint(Canvas canvas, Size size) {
    final r = radius.toRRect(Offset.zero & size);
    if (rim case final c?) {
      final outer = Path()..addRRect(r);
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          outer,
          outer.shift(const Offset(0, 1)),
        ),
        Paint()..color = c,
      );
    }
    if (dash case final c?) {
      final p = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = width;
      final path = Path()..addRRect(r.deflate(width / 2));
      for (final m in path.computeMetrics()) {
        for (double d = 0; d < m.length; d += 3 * width + 2 * width) {
          canvas.drawPath(
            m.extractPath(d, math.min(d + 3 * width, m.length)),
            p,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Edge old) =>
      old.radius != radius || old.rim != rim || old.dash != dash;
}

/// A dashed line across, such as between the rows of the full list.
class _DashLine extends CustomPainter {
  final Color color;
  const _DashLine(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final y = size.height - 0.75;
    for (double x = 0; x < size.width; x += 7.5) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4.5, size.width), y),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_DashLine old) => old.color != color;
}

/// The sky that fills a card as its owner finishes their day: from the left
/// ([side]) or from the bottom up, with a hand-drawn wavy edge.
class _Fill extends CustomPainter {
  final double percent;
  final bool side;
  final Color color;
  const _Fill(this.percent, {required this.side, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (percent <= 0) return;
    canvas.scale(size.width / 100, size.height / 100);
    final paint = Paint()..color = color;
    if (percent >= 100) {
      canvas.drawRect(const Rect.fromLTWH(0, 0, 100, 100), paint);
      return;
    }
    final p = percent;
    final path = Path();
    if (side) {
      path
        ..moveTo(0, 0)
        ..lineTo(p - 1, 0)
        ..cubicTo(p + 2, 22, p - 3, 45, p, 62)
        ..cubicTo(p + 3, 79, p + 2, 88, p - 1, 100)
        ..lineTo(0, 100)
        ..close();
    } else {
      final y = 100 - p;
      path
        ..moveTo(0, y + 2)
        ..cubicTo(22, y - 5, 40, y + 6, 60, y)
        ..cubicTo(80, y - 6, 88, y - 3, 100, y + 2)
        ..lineTo(100, 100)
        ..lineTo(0, 100)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_Fill old) =>
      old.percent != percent || old.side != side || old.color != color;
}

/// The sheet's paper: a warm glow low on the left, a cool one top right.
class SheetSky extends CustomPainter {
  final Paper paper;
  const SheetSky(this.paper);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper.background);
    void glow(Offset at, double rx, double ry, Color c) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(1, ry / rx);
      canvas.drawCircle(
        Offset.zero,
        rx,
        Paint()
          ..shader = RadialGradient(
            colors: [c, c.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: rx)),
      );
      canvas.restore();
    }

    glow(Offset(0, size.height * .88), 300, 300, paper.warmGlow);
    glow(Offset(size.width, size.height * .06), 330, 300, paper.coolGlow);
  }

  @override
  bool shouldRepaint(SheetSky old) => old.paper != paper;
}

/// The big "You" card: "3 of 5 done", filling with sky from the left.
class _YouCard extends StatelessWidget {
  final CircleMember me;
  const _YouCard(this.me);

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    final all = !me.rest && me.counted > 0 && me.done >= me.counted;
    final (title, line) = me.rest
        ? ('Rest day', 'Nothing due today.')
        : all
        ? ('All done!', 'Rest up. See you tomorrow.')
        : (
            '${me.done} of ${me.counted} done',
            '${me.counted - me.done} to go today',
          );
    return Semantics(
      label: me.rest
          ? 'You, nothing due today'
          : 'You, ${me.done} of ${me.counted} done today',
      excludeSemantics: true,
      child: _Box(
        radius: BorderRadius.circular(22),
        color: ink.paper.glass,
        shadow: ink.card,
        rim: true,
        grain: true,
        height: 96,
        padding: const EdgeInsets.fromLTRB(18, 15, 18, 0),
        under: CustomPaint(
          painter: _Fill(
            me.rest ? 0 : me.percent.toDouble(),
            side: true,
            color: ink.pop,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, maxLines: 1, style: sheetHand(36, color: ink.ink)),
            const SizedBox(height: 3),
            Text(line, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
const _dayNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

/// One small day card of the week. [state] null draws an empty dashed card
/// while the week loads.
class _Day extends StatelessWidget {
  final int index;
  final WeekDayState? state;
  final bool today;
  const _Day(this.index, this.state, {this.today = false});

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    final s = state;
    final radius = const BorderRadius.only(
      topLeft: Radius.circular(4),
      topRight: Radius.circular(4),
      bottomRight: Radius.circular(11),
      bottomLeft: Radius.circular(4),
    );
    if (s == null) {
      return _Box(radius: radius, dashed: ink.dash, width: 43, height: 55);
    }
    // Later days and days with nothing due are dashed paper.
    final open =
        s == WeekDayState.rest || (s == WeekDayState.pending && !today);
    final head = today
        ? ink.acc
        : s == WeekDayState.notPerfect
        ? ink.flat
        : open
        ? Colors.transparent
        : ink.pop;
    final letter = today
        ? ink.onAcc
        : s == WeekDayState.perfect
        ? ink.ink
        : ink.mut;
    final mark = switch (s) {
      WeekDayState.perfect => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: HandTick(size: 26, color: ink.acc),
      ),
      WeekDayState.notPerfect => _Mark('–', ink.mut),
      WeekDayState.rest => _Mark('·', ink.mut),
      WeekDayState.pending => const SizedBox(),
    };
    final card = _Box(
      radius: radius,
      color: open ? null : ink.paper.glass,
      shadow: open ? const [] : (today ? ink.lift : ink.low),
      rim: !open,
      dashed: open ? ink.dash : null,
      width: today ? 47 : 43,
      height: today ? 64 : 55,
      child: Column(
        children: [
          Container(
            height: today ? 22 : 19,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: head,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
              ),
            ),
            child: Text(
              _letters[index],
              style: TextStyle(
                fontSize: 13,
                height: 1,
                fontWeight: FontWeight.w600,
                color: letter,
              ),
            ),
          ),
          mark,
        ],
      ),
    );
    return Semantics(
      label:
          '${_dayNames[index]}${today ? ', today' : ''}: '
          '${switch (s) {
            WeekDayState.perfect => 'perfect',
            WeekDayState.notPerfect => 'not perfect',
            WeekDayState.pending => today ? 'still open' : 'not yet',
            WeekDayState.rest => 'nothing scheduled',
          }}',
      excludeSemantics: true,
      child: today
          ? CustomPaint(
              // Today's ring sits inside its edge.
              foregroundPainter: _Ring(radius, ink.acc),
              child: card,
            )
          : card,
    );
  }
}

class _Mark extends StatelessWidget {
  final String text;
  final Color color;
  const _Mark(this.text, this.color);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: 26, height: 30 / 26, color: color),
  );
}

/// Today's 2.5 px ring, inside the card's edge.
class _Ring extends CustomPainter {
  final BorderRadius radius;
  final Color color;
  const _Ring(this.radius, this.color);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    radius.toRRect(Offset.zero & size).deflate(1.25),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5,
  );

  @override
  bool shouldRepaint(_Ring old) => old.color != color || old.radius != radius;
}

/// A friend's card: their name, how far they are, filling with sky.
class _FriendCard extends StatelessWidget {
  final CircleMember friend;

  /// The only friend: a wide card that fills from the left.
  final bool wide;
  final double? width;
  const _FriendCard(this.friend, {this.wide = false, this.width});

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    final f = friend;
    final p = f.rest ? 0 : f.percent.clamp(0, 100);
    final quiet = f.rest || p == 0;
    return Semantics(
      label: circleFriendLabel(f),
      excludeSemantics: true,
      child: _Box(
        radius: BorderRadius.circular(18),
        color: ink.paper.background,
        shadow: ink.card,
        rim: true,
        grain: true,
        width: width,
        height: 96,
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 0),
        under: CustomPaint(
          painter: _Fill(p.toDouble(), side: wide, color: ink.pop),
        ),
        child: SizedBox(
          // The full width, so the status line is not as narrow as the name.
          width: double.infinity,
          height: 86,
          child: Stack(
            children: [
              Text(
                f.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Positioned(
                left: 0,
                bottom: 9,
                child: Text(
                  f.rest
                      ? 'Rest day'
                      : p >= 100
                      ? 'Done'
                      : p == 0
                      ? 'Not yet'
                      : '$p%',
                  style: sheetHand(
                    quiet ? 21 : 26,
                    color: quiet ? ink.mut : ink.ink,
                  ),
                ),
              ),
              if (p >= 100)
                Positioned(
                  right: -5,
                  bottom: 10,
                  child: HandTick(size: 25, color: ink.acc),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small sky button inside the sheet, such as "See all 6" and Back.
class _PopButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _PopButton(this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: _Box(
          radius: BorderRadius.circular(10),
          color: ink.pop,
          shadow: ink.low,
          rim: true,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 36,
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ink.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The privacy line under the friends.
class _Privacy extends StatelessWidget {
  const _Privacy();

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.lock_rounded, size: 16, color: ink.mut),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              StakesScope.on(context)
                  ? 'Friends see how many you finished. Never your habits or stakes.'
                  : 'Friends see how many you finished. Never your habits.',
              style: TextStyle(fontSize: 14, height: 1.35, color: ink.mut),
            ),
          ),
        ],
      ),
    );
  }
}

/// The day sheet, opened from Today: you, your week and your circle. It is
/// rebuilt live while open, so a check-in or a friend's progress shows.
Future<void> showDaySheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      builder: builder,
    );

/// The approved look D: "Your day" with Wisp on the You card, the week as
/// 7 small day cards, and friends as day cards on a note below. Wisp's
/// butterfly flies over the sheet and lands on today.
class DaySheet extends StatefulWidget {
  final DaySection at;
  final CircleMember me;

  /// Null while loading, or when it failed ([friendsFailed]).
  final List<CircleMember>? friends;
  final bool friendsFailed;

  /// Null while loading, or when it failed ([weekFailed]).
  final PerfectWeek? week;
  final bool weekFailed;

  /// The freeze count, or null to show none (Free, a cap of 0, not loaded).
  final ({int have, int cap})? freezes;
  final VoidCallback onInvite;
  const DaySheet({
    super.key,
    required this.at,
    required this.me,
    required this.friends,
    required this.friendsFailed,
    required this.week,
    required this.weekFailed,
    required this.freezes,
    required this.onInvite,
  });

  @override
  State<DaySheet> createState() => _DaySheetState();
}

/// The butterfly's flight, in ms from the sheet opening: it waits, flies,
/// and today's card dips as it lands.
const _wait = 300, _fly = 2700, _dipAt = _wait + _fly - 60, _dip = 560;

/// How long one thing moves; Wisp holds still meanwhile.
const _calmAfter = _wait + _fly + 700, _hops = 700;

/// The quiet time between the butterfly's small flutters.
const _flutterEvery = Duration(seconds: 6);

class _DaySheetState extends State<DaySheet> with TickerProviderStateMixin {
  late final _flight = AnimationController(vsync: this);
  late final _flutter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _swap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  final _stack = GlobalKey();
  final _today = GlobalKey();
  final _circle = GlobalKey();
  final _week = GlobalKey();
  final _scroll = ScrollController();
  Timer? _next;
  Map<String, int>? _order;
  bool _list = false, _flown = false, _buzzed = false;

  /// The butterfly's resting place on today's card, in the sheet.
  Offset? _land;
  List<_Frame> _frames = const [];

  bool get _busy => _flight.isAnimating || _flutter.isAnimating;
  bool get _calm => MediaQuery.disableAnimationsOf(context);

  bool get _perfect {
    final w = widget.week;
    return w != null && weekTitle(w.days) == 'Perfect week!';
  }

  @override
  void initState() {
    super.initState();
    _flight
      ..addListener(_onFlight)
      ..addStatusListener(_onStatus);
    _flutter.addStatusListener(_onStatus);
    _scroll.addListener(_measure);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = switch (widget.at) {
        DaySection.top => null,
        DaySection.circle => _circle,
        DaySection.week => _week,
      }?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onFlight() {
    final ms = _flight.value * (_flight.duration?.inMilliseconds ?? 0);
    if (!_buzzed && ms >= _wait + _fly) {
      _buzzed = true;
      HapticFeedback.lightImpact();
    }
  }

  void _onStatus(AnimationStatus s) {
    if (!mounted) return;
    setState(() {}); // Wisp holds still only while something moves.
    if (s == AnimationStatus.completed) _rest();
  }

  /// A small flutter now and then, 6 s after the last movement ends.
  void _rest() {
    _next?.cancel();
    _next = Timer(_flutterEvery, () {
      if (!mounted) return;
      if (_list || _land == null) return _rest();
      _flutter.forward(from: 0);
    });
  }

  /// Finds today's card and, once the week shows, starts the flight.
  void _measure() {
    if (!mounted) return;
    final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
    final card = _today.currentContext?.findRenderObject() as RenderBox?;
    final w = widget.week;
    Offset? land;
    if (stack != null && card != null && card.hasSize && w != null) {
      final at = card.localToGlobal(Offset.zero, ancestor: stack);
      final done = w.days[w.today] == WeekDayState.perfect;
      land = at + (done ? const Offset(22, -17) : const Offset(19, 18));
    }
    if (land != _land) setState(() => _land = land);
    if (land == null || _flown) return;
    _flown = true;
    if (_calm) return;
    _frames = _flightFrames(land, stack!.size.width);
    _flight.duration = Duration(
      milliseconds: _calmAfter + (_perfect ? _hops : 0),
    );
    _flight.forward(from: 0);
  }

  void _openList(bool open) {
    setState(() => _list = open);
    if (!_calm) _swap.forward(from: 0);
  }

  @override
  void dispose() {
    _next?.cancel();
    _flight.dispose();
    _flutter.dispose();
    _swap.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Friends in the order they had when the sheet opened: numbers stay live,
  /// but cards never jump.
  List<CircleMember>? get _friends {
    final f = widget.friends;
    if (f == null) return null;
    final order = _order ??= {
      for (final (i, m) in circleOrder(f).indexed) m.name: i,
    };
    final fresh = circleOrder(f.where((m) => !order.containsKey(m.name)));
    return [
      ...f.where((m) => order.containsKey(m.name)).toList()
        ..sort((a, b) => order[a.name]! - order[b.name]!),
      ...fresh,
    ];
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final ink = SheetInk.of(context);
    final friends = _friends;
    final body = _list && friends != null
        ? _fullList(context, ink, friends)
        : _day(context, ink, friends);
    return PopScope(
      canPop: !_list,
      onPopInvokedWithResult: (did, _) {
        if (!did) _openList(false);
      },
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 16,
          height: 1.35,
          letterSpacing: 0,
          color: ink.ink,
        ),
        child: AnimatedBuilder(
          animation: _swap,
          builder: (context, child) {
            final v = const Cubic(.22, 1, .36, 1).transform(_swap.value);
            return Transform.translate(
              offset: Offset(0, 40 * (1 - v)),
              child: Opacity(opacity: .4 + .6 * v, child: child),
            );
          },
          child: body,
        ),
      ),
    );
  }

  Widget _day(BuildContext context, SheetInk ink, List<CircleMember>? friends) {
    final mq = MediaQuery.of(context);
    final week = widget.week;
    final showWeek = week != null || !widget.weekFailed;
    final showCircle = friends != null || !widget.friendsFailed;
    const wispWidth = 184.0;
    final wispHeight = wispWidth / WispPose.crawling.aspect;
    return Stack(
      key: _stack,
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: CustomPaint(
            painter: SheetSky(ink.paper),
            child: DecoratedBox(
              decoration: const BoxDecoration(image: sheetGrain),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: mq.size.height * .85),
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    10,
                    14,
                    10,
                    math.max(30, mq.padding.bottom + 8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 32,
                          height: 4,
                          decoration: BoxDecoration(
                            color: ink.mut.withValues(alpha: .5),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 84,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 32),
                                    child: Text(
                                      'Your day',
                                      style: sheetHand(33, color: ink.ink),
                                    ),
                                  ),
                                ),
                                _YouCard(widget.me),
                              ],
                            ),
                            Positioned(
                              right: 6,
                              top: 84 + 22 - wispHeight,
                              child: IgnorePointer(
                                child: TickerMode(
                                  enabled: !_busy,
                                  child: Wisp(
                                    week == null && !widget.weekFailed
                                        ? WispClip.crawlNap
                                        : WispClip.lookAround,
                                    width: wispWidth,
                                    semanticLabel: null,
                                    hide: Wisp.butterfly,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showWeek)
                        KeyedSubtree(
                          key: _week,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 17, 6, 0),
                            child: _weekPart(ink, week),
                          ),
                        ),
                      if (showCircle)
                        KeyedSubtree(
                          key: _circle,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 15),
                            child: _note(ink, friends),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_land case final land? when week != null)
          Positioned(
            left: land.dx,
            top: land.dy,
            child: IgnorePointer(child: _butterfly()),
          ),
      ],
    );
  }

  Widget _weekPart(SheetInk ink, PerfectWeek? week) {
    final f = widget.freezes;
    var others = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                week == null ? 'Your week' : weekTitle(week.days),
                style: sheetHand(27, color: ink.ink),
              ),
            ),
            if (f != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: ink.pop,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.ac_unit_rounded, size: 15, color: ink.link),
                    const SizedBox(width: 5),
                    Text(
                      '${f.have} of ${f.cap} freezes',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ink.ink,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: SizedBox(
            height: 64,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  if (week == null)
                    const _Day(0, null)
                  else if (i == week.today)
                    KeyedSubtree(
                      key: _today,
                      child: AnimatedBuilder(
                        animation: _flight,
                        builder: (_, child) => Transform(
                          alignment: Alignment.center,
                          transform: _todayDip(),
                          child: child,
                        ),
                        child: _Day(i, week.days[i], today: true),
                      ),
                    )
                  else
                    _hop(others++, _Day(i, week.days[i])),
              ],
            ),
          ),
        ),
        Text(
          week == null
              ? 'Getting your week...'
              : weekLine(
                  week.days,
                  today: week.today,
                  earns: week.earns,
                  full: f != null && f.have >= f.cap,
                ),
          style: TextStyle(fontSize: 16, color: ink.mut),
        ),
      ],
    );
  }

  /// In a perfect week, after the butterfly lands, the other days hop in turn.
  Widget _hop(int n, Widget day) {
    if (!_perfect) return day;
    return AnimatedBuilder(
      animation: _flight,
      builder: (_, child) {
        final ms = _flight.value * (_flight.duration?.inMilliseconds ?? 0);
        final t = ((ms - (_wait + _fly + 500 + n * 75)) / 320).clamp(0.0, 1.0);
        final e = Curves.easeInOut.transform(t);
        final y = _flight.isAnimating ? -7 * (1 - (2 * e - 1).abs()) : 0.0;
        return Transform.translate(offset: Offset(0, y), child: child);
      },
      child: day,
    );
  }

  /// Today's card: tilted 3° left, dipping under the landing butterfly.
  Matrix4 _todayDip() {
    final (y, deg) = _dipAt$([0, 6, -3, 0], [-3, -8, 0, -3]);
    return Matrix4.translationValues(0, y, 0)..rotateZ(deg * math.pi / 180);
  }

  /// The dip's two keyed values at the flight's current time, or their
  /// resting values.
  (double, double) _dipAt$(List<double> a, List<double> b) {
    final ms = _flight.value * (_flight.duration?.inMilliseconds ?? 0);
    final t = (ms - _dipAt) / _dip;
    if (!_flight.isAnimating || t <= 0 || t >= 1) return (a.last, b.last);
    final e = Curves.easeOut.transform(t);
    const at = [0.0, .3, .65, 1.0];
    var i = 0;
    while (i < 2 && e > at[i + 1]) {
      i++;
    }
    final f = (e - at[i]) / (at[i + 1] - at[i]);
    return (a[i] + (a[i + 1] - a[i]) * f, b[i] + (b[i + 1] - b[i]) * f);
  }

  Widget _butterfly() => AnimatedBuilder(
    animation: Listenable.merge([_flight, _flutter]),
    builder: (context, _) {
      var outer = Matrix4.identity();
      final ms = _flight.value * (_flight.duration?.inMilliseconds ?? 0);
      if (_flight.isAnimating && ms < _wait + _fly && _frames.isNotEmpty) {
        final q = ((ms - _wait) / _fly).clamp(0.0, 1.0) * (_frames.length - 1);
        final i = q.floor().clamp(0, _frames.length - 2);
        outer = _frames[i].lerp(_frames[i + 1], q - i).matrix;
      } else if (_flutter.isAnimating) {
        final v = _flutter.value, s = math.sin(2 * math.pi * v);
        outer = Matrix4.translationValues(9 * s, -20 * math.sin(math.pi * v), 0)
          ..rotateZ(8 * s * math.pi / 180)
          ..scaleByDouble(1 - .6 * math.sin(5 * math.pi * v).abs(), 1, 1, 1);
      }
      final (y, sx) = _dipAt$([0, 6, -3, 0], [1, .6, 1, 1]);
      return Transform(
        alignment: Alignment.center,
        transform: outer,
        child: Transform(
          alignment: const Alignment(-.36, .6),
          transform: Matrix4.translationValues(0, y, 0)
            ..scaleByDouble(sx, 1, 1, 1),
          child: const Image(image: visitButterfly, width: 38),
        ),
      );
    },
  );

  Widget _note(SheetInk ink, List<CircleMember>? friends) {
    final n = friends?.length ?? 0;
    final pad = const EdgeInsets.symmetric(horizontal: 14);
    final ghost = _Box(
      radius: BorderRadius.circular(18),
      dashed: ink.dash,
      height: 96,
    );
    return _Box(
      radius: const BorderRadius.only(
        topLeft: Radius.circular(5),
        topRight: Radius.circular(5),
        bottomRight: Radius.circular(26),
        bottomLeft: Radius.circular(5),
      ),
      color: ink.paper.glass,
      shadow: ink.low,
      rim: true,
      grain: true,
      padding: const EdgeInsets.fromLTRB(0, 11, 0, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: pad,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Your circle today',
                      style: sheetHand(27, color: ink.ink),
                    ),
                  ),
                  if (n > 3) _PopButton('See all $n', () => _openList(true)),
                ],
              ),
            ),
          ),
          if (friends == null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 12),
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: ghost),
                  ],
                ],
              ),
            ),
            Padding(
              padding: pad,
              child: Text(
                'Getting your friends...',
                style: TextStyle(color: ink.mut),
              ),
            ),
          ] else if (friends.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: Text(
                'Habits stick better with a friend.',
                style: TextStyle(color: ink.mut),
              ),
            ),
            Padding(
              padding: pad,
              child: PaperButton(
                label: 'Invite a friend',
                icon: Icons.person_add_alt_1_rounded,
                onPressed: widget.onInvite,
              ),
            ),
          ] else ...[
            if (n <= 3)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 12),
                child: Row(
                  children: [
                    for (final (i, f) in friends.indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: _FriendCard(f, wide: n == 1)),
                    ],
                  ],
                ),
              )
            else
              SizedBox(
                height: 9 + 96 + 14,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 14),
                  children: [
                    for (final (i, f)
                        in friends.take(n > 6 ? 5 : n).indexed) ...[
                      if (i > 0) const SizedBox(width: 9),
                      _FriendCard(f, width: 93),
                    ],
                    if (n > 6) ...[
                      const SizedBox(width: 9),
                      Semantics(
                        button: true,
                        label: '${n - 5} more friends',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () => _openList(true),
                          child: _Box(
                            radius: BorderRadius.circular(18),
                            dashed: ink.dash,
                            width: 93,
                            height: 96,
                            child: SizedBox(
                              width: 93,
                              height: 96,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '+${n - 5}',
                                    style: sheetHand(30, color: ink.ink),
                                  ),
                                  const Text(
                                    'more',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            Padding(padding: pad, child: const _Privacy()),
          ],
        ],
      ),
    );
  }

  /// "See all": every friend on Wisp's note, in groups, you first.
  Widget _fullList(
    BuildContext context,
    SheetInk ink,
    List<CircleMember> friends,
  ) {
    final mq = MediaQuery.of(context);
    final me = widget.me;
    const wispWidth = 190.0;
    // The note's sides are 20; "You" reaches 10 further out on its sky.
    Widget row(String name, String p, bool done, {bool mine = false}) {
      final line = Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sheetHand(25, color: ink.ink),
            ),
          ),
          if (p.isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(p, style: sheetHand(22, color: mine ? ink.ink : ink.mut)),
          ],
          if (done) ...[
            const SizedBox(width: 10),
            HandTick(size: 24, color: ink.acc),
          ],
        ],
      );
      return mine
          ? Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: ink.pop,
                borderRadius: BorderRadius.circular(10),
              ),
              child: line,
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                height: 42,
                child: CustomPaint(painter: _DashLine(ink.sep), child: line),
              ),
            );
    }

    List<Widget> part(String title, bool Function(CircleMember) keep) {
      final xs = friends.where(keep).toList();
      if (xs.isEmpty) return const [];
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 15, 10, 0),
          child: Text(title, style: sheetHand(20, color: ink.link)),
        ),
        for (final f in xs)
          row(
            f.name,
            f.rest || f.percent >= 100
                ? ''
                : f.percent <= 0
                ? 'not yet'
                : '${f.percent}%',
            !f.rest && f.percent >= 100,
          ),
      ];
    }

    final note = _Box(
      radius: const BorderRadius.only(
        topLeft: Radius.circular(5),
        topRight: Radius.circular(5),
        bottomRight: Radius.circular(26),
        bottomLeft: Radius.circular(5),
      ),
      color: ink.paper.glass,
      shadow: ink.low,
      rim: true,
      grain: true,
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.min(560 - 20, mq.size.height * .85 - 20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 10),
                _PopButton('Back', () => _openList(false)),
                Expanded(
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(
                        color: ink.mut.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 72),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Text(
                'Your circle today',
                style: sheetHand(33, color: ink.ink),
              ),
            ),
            Flexible(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: const [
                    Colors.black,
                    Colors.black,
                    Colors.transparent,
                  ],
                  stops: [0, ((r.height - 34) / r.height).clamp(0, 1), 1],
                ).createShader(r),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 26),
                  children: [
                    row(
                      'You',
                      me.rest ? 'rest day' : '${me.done} of ${me.counted}',
                      !me.rest && me.counted > 0 && me.done >= me.counted,
                      mine: true,
                    ),
                    ...part('Still going', (f) => !f.rest && f.percent < 100),
                    ...part('All done', (f) => !f.rest && f.percent >= 100),
                    ...part('Rest day', (f) => f.rest),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, 14 + mq.padding.bottom),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          note,
          Positioned(
            right: 30,
            top: 26 - wispWidth / WispPose.crawling.aspect,
            child: IgnorePointer(
              child: Wisp(
                WispClip.lookAround,
                width: wispWidth,
                semanticLabel: null,
                hide: Wisp.butterfly,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One frame of the flight: where the butterfly is, relative to where it
/// lands, how it turns and how its wings fold.
class _Frame {
  final double dx, dy, deg, sx, sy;
  const _Frame(this.dx, this.dy, this.deg, this.sx, this.sy);

  _Frame lerp(_Frame b, double t) => _Frame(
    dx + (b.dx - dx) * t,
    dy + (b.dy - dy) * t,
    deg + (b.deg - deg) * t,
    sx + (b.sx - sx) * t,
    sy + (b.sy - sy) * t,
  );

  Matrix4 get matrix => Matrix4.translationValues(dx, dy, 0)
    ..rotateZ(deg * math.pi / 180)
    ..scaleByDouble(sx, sy, 1, 1);
}

/// The approved flight, as the mockup's path() draws it on a 376 px sheet:
/// from Wisp's head up over the sheet's top edge, left across, down past
/// the You card, under it, and down onto today from the upper right. It
/// beats its wings 11 times and turns to face the way it flies.
List<_Frame> _flightFrames(Offset land, double width) {
  final x = land.dx, y = land.dy, k = width / 376;
  final p = <List<double>>[
    [0, 300 * k, 14],
    [.1, 290 * k, -22],
    [.27, 190 * k, -58],
    [.43, 64 * k, -14],
    [.55, 42 * k, 78],
    [.66, math.min(130 * k, x - 10), 132],
    [.77, math.min(x + 44, 322 * k), y - 92],
    [.88, x + 12, y - 44],
    [1, x, y],
  ];
  double at(double u, int c) {
    var i = 0;
    while (i < p.length - 2 && u > p[i + 1][0]) {
      i++;
    }
    final a = p[i], b = p[i + 1], h = b[0] - a[0], t = (u - a[0]) / h;
    double m(int j) => j <= 0 || j >= p.length - 1
        ? 0
        : (p[j + 1][c] - p[j - 1][c]) / (p[j + 1][0] - p[j - 1][0]);
    final t2 = t * t, t3 = t2 * t;
    return (2 * t3 - 3 * t2 + 1) * a[c] +
        (t3 - 2 * t2 + t) * h * m(i) +
        (3 * t2 - 2 * t3) * b[c] +
        (t3 - t2) * h * m(i + 1);
  }

  const n = 110, e = .004;
  var face = 1.0;
  return [
    for (var i = 0; i <= n; i++)
      () {
        final u = i / n, end = i == n;
        final vx =
            (at(math.min(1, u + e), 1) - at(math.max(0, u - e), 1)) / (2 * e);
        final want = u > .93 ? 1 : (vx > 120 ? -1 : 1);
        face += (want - face) * .22;
        final beat = .5 + .5 * math.cos(2 * math.pi * u * 11);
        final wing = end ? 1.0 : .38 + .62 * beat;
        final bob = end
            ? 0.0
            : 5 * math.sin(2 * math.pi * u * 11) * math.sin(math.pi * u);
        final z = .7 + .55 * math.sin(math.pi * math.min(1, u * 1.02)) + .3 * u;
        final size = end ? 1.0 : math.min(1.35, z);
        final w = end
            ? 1.0
            : (face == 0 ? 1 : face.sign) * math.max(.2, face.abs()) * wing;
        return _Frame(
          at(u, 1) - x,
          at(u, 2) - y + bob,
          end ? 0 : 12 * math.sin(u * 9) * (1 - u),
          size * w,
          size,
        );
      }(),
  ];
}
