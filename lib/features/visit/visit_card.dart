import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import 'visit_controller.dart';

/// Paper's link colour for calendar marks, else the accent.
Color visitLink(BuildContext context) =>
    Theme.of(context).extension<Paper>()?.link ??
    GlassTokens.of(context).accent;

/// A visit streak number, with a comma from 1,000.
String visitNumber(int n) {
  final s = '$n';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0 && s[i - 1] != '-') b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// "N days" for the visit streak.
String visitDays(int n) => n == 1 ? '1 day' : '${visitNumber(n)} days';

/// Where a visit streak number shows.
enum VisitNumberAt { page, card, row, line }

/// The 1 size rule for the visit streak number, in Gaegu: the paper never
/// grows, so the number steps down with each digit past 2 (5 or more is
/// the smallest). [VisitNumberAt.line] sizes the sheet's 1 line by the
/// number it names.
double visitNumberSize(int n, VisitNumberAt at) {
  const sizes = {
    2: [150.0, 42.0, 28.0, 25.0],
    3: [100.0, 42.0, 28.0, 25.0],
    4: [64.0, 34.0, 24.0, 22.0],
    5: [52.0, 30.0, 22.0, 22.0],
  };
  return sizes['${n.abs()}'.length.clamp(2, 5)]![at.index];
}

/// The card's "Visit streak" label.
class VisitLegend extends StatelessWidget {
  final String label;
  final double size;
  const VisitLegend({super.key, this.label = 'Visit streak', this.size = 15});

  @override
  Widget build(BuildContext context) => Text(
    label,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: visitLink(context),
    ),
  );
}

/// Wisp on the card. The session bootstrap preloads it, so the card never
/// appears without Wisp for a frame.
const visitWisp = AssetImage('assets/brand/wisp1.webp');

/// Wisp's butterfly, the visit streak's mark.
const visitButterfly = AssetImage('assets/brand/visit_butterfly.webp');

/// How long the butterfly flies on the first open of a day, from Wisp's
/// hand round the card to the count.
const visitLanding = Duration(milliseconds: 2500);

/// The daily landing, for the visit streak's count on the empty Today
/// ([VisitCard]) and on Today's "Day N" sign:
/// - Over [visitLanding]: the butterfly lifts off [from] (Wisp), loops
///   round [around] about 1½ times and lands on [builder]'s mark, drawn
///   above the screen. As it lands the count steps N−1 → N (a first visit
///   or a restart shows 1 at once).
/// - As it lands: 1 light haptic, if the phone allows it.
/// - Reduce Motion: the butterfly already sits on the count, 1 light haptic
///   on entry.
/// - A later open the same day ([VisitGreeting.counted]), or the count
///   built again on the first open (refresh, tab switch, the top that shows
///   it changing): the final state at once, no haptic.
class VisitLanding extends StatefulWidget {
  final VisitGreeting greeting;

  /// Where the butterfly lifts off, on screen. Null: 40 in from the right
  /// of [around], halfway down.
  final Offset? Function()? from;

  /// What it loops round, on screen. Null: this widget.
  final Rect? Function()? around;

  /// The mark's width (its height follows the picture), and whether it
  /// faces left.
  final double markWidth;
  final bool flip;

  /// The count to show now (the old one until touchdown), and the mark to
  /// place next to it.
  final Widget Function(BuildContext context, int count, Widget mark) builder;

  /// The dev menu's demo: it plays on every first build and never marks
  /// today's landing as played.
  final bool demo;

  /// Called when the landing starts to fly.
  final VoidCallback? onFly;

  const VisitLanding({
    super.key,
    required this.greeting,
    required this.builder,
    this.from,
    this.around,
    this.markWidth = 36,
    this.flip = false,
    this.demo = false,
    this.onFly,
  });

  // The day the landing last played. It outlives the count, so a remount
  // on the same open never buzzes twice.
  static DateTime? _played;

  @visibleForTesting
  static void resetPlayed() => _played = null;

  @override
  State<VisitLanding> createState() => _VisitLandingState();
}

class _VisitLandingState extends State<VisitLanding>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: visitLanding,
  );
  final _mark = GlobalKey();

  /// The landing flight, above the screen while it flies.
  OverlayEntry? _landing;
  Timer? _buzz;
  bool _started = false;

  Size get _markSize => Size(widget.markWidth, widget.markWidth * 31 / 36);

  /// The butterfly's centre in its slot, after the 2 px lift.
  Offset get _centre => _markSize.center(const Offset(0, -2));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final day = widget.greeting.streak.today;
    if (widget.greeting.counted ||
        (!widget.demo && VisitLanding._played == day)) {
      _t.value = 1;
      return;
    }
    if (!widget.demo) VisitLanding._played = day;
    if (MediaQuery.of(context).disableAnimations) {
      _t.value = 1;
      HapticFeedback.lightImpact();
      return;
    }
    // Flies once the first frame has placed the start and the count.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _landing = OverlayEntry(
        builder: (_) => IgnorePointer(
          child: AnimatedBuilder(animation: _t, builder: _landingFrame),
        ),
      );
      Overlay.of(context, rootOverlay: true).insert(_landing!);
      widget.onFly?.call();
      _t.forward().whenCompleteOrCancel(_endLanding);
    });
    _buzz = Timer(visitLanding, HapticFeedback.lightImpact);
  }

  void _endLanding() {
    _landing?.remove();
    _landing = null;
  }

  /// The landing butterfly at this frame, placed from where the start, the
  /// loop and the count are now, so a scroll during the flight never moves
  /// its landing spot.
  Widget _landingFrame(BuildContext context, Widget? _) {
    final own = this.context.findRenderObject() as RenderBox?;
    final mark = _mark.currentContext?.findRenderObject() as RenderBox?;
    if (_t.isCompleted ||
        own == null ||
        mark == null ||
        !own.hasSize ||
        !mark.hasSize) {
      return const SizedBox.shrink();
    }
    final rect =
        widget.around?.call() ?? own.localToGlobal(Offset.zero) & own.size;
    final start =
        widget.from?.call() ?? Offset(rect.right - 40, rect.center.dy);
    final end = mark.localToGlobal(_centre);
    final f = landingAt(_t.value, start, end, rect);
    final size = _markSize;
    return Stack(
      children: [
        Positioned(
          left: f.centre.dx - _centre.dx,
          top: f.centre.dy - _centre.dy,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..rotateZ(widget.flip ? -f.tilt : f.tilt)
              ..scaleByDouble(
                f.scale * f.flap * (widget.flip ? -1 : 1),
                f.scale,
                1,
                1,
              ),
            child: Image(
              image: visitButterfly,
              width: size.width,
              height: size.height,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    // Gone early: no buzz.
    _buzz?.cancel();
    _endLanding();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.greeting;
    final size = _markSize;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) => widget.builder(
        context,
        _t.value < _touchdown ? g.from : g.count,
        // Hidden while the landing flies above the screen.
        Opacity(
          key: _mark,
          opacity: _t.isCompleted ? 1 : 0,
          child: Transform.translate(
            // Sits a little high, on the count's x-height.
            offset: const Offset(0, -2),
            child: Transform.flip(
              flipX: widget.flip,
              child: Image(
                image: visitButterfly,
                width: size.width,
                height: size.height,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Today's visit streak on the empty Today (no habits yet), with no box of
/// its own: "Visit streak", the count in Gaegu with the butterfly, and a
/// hello line. The butterfly lands on the count on the first open of a day
/// ([VisitLanding]), from the right of the card. Tap opens the visit sheet.
/// It can't be closed.
class VisitCard extends StatelessWidget {
  final VisitGreeting greeting;
  final VoidCallback onOpen;

  /// The local hour, for the hello line.
  final int hour;

  /// The dev menu's demo card ([VisitLanding.demo]).
  final bool demo;

  const VisitCard({
    super.key,
    required this.greeting,
    required this.onOpen,
    required this.hour,
    this.demo = false,
  });

  @override
  Widget build(BuildContext context) {
    final g = greeting;
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      button: true,
      label: '${g.legend}, ${visitDays(g.count)}. ${g.subtitle(hour)}',
      hint: 'Opens your visit streak',
      excludeSemantics: true,
      onTap: onOpen,
      child: Pressable(
        scale: 0.98,
        onTap: onOpen,
        // Full width, so the space on the right stays the same as before
        // (Wisp sits there on the empty Today, under it); grows with
        // larger text, so it never clips.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 98,
          ),
          child: VisitLanding(
            greeting: g,
            demo: demo,
            builder: (context, count, mark) => Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 130, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VisitLegend(label: g.legend),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Count(n: count, widest: g.count),
                        const SizedBox(width: 4),
                        mark,
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    g.subtitle(hour),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      height: 18 / 14,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "N days" in Gaegu. It keeps the width of [widest], so the butterfly
/// never shifts when the count steps.
class _Count extends StatelessWidget {
  final int n;
  final int widest;
  const _Count({required this.n, required this.widest});

  Widget _text(BuildContext context, int n) => Text(
    visitDays(n),
    maxLines: 1,
    softWrap: false,
    style: TextStyle(
      fontFamily: 'Gaegu',
      fontSize: visitNumberSize(widest, VisitNumberAt.card),
      // The same line height at every size: the card never changes height.
      height: 36.5 / visitNumberSize(widest, VisitNumberAt.card),
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
      wordSpacing: -9,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: const Offset(0, -2),
    child: Stack(
      children: [
        if (n != widest) Opacity(opacity: 0, child: _text(context, widest)),
        _text(context, n),
      ],
    ),
  );
}

/// When the landing butterfly touches the count, as a share of
/// [visitLanding]: the count steps here.
const _touchdown = 0.96;

/// Where the landing butterfly is at [t] (0 → 1 over [visitLanding]): from
/// [start] (Wisp's hand) out to an ellipse just round [card], about 1½
/// loops round it, then in to [end] (its place on the count). Wings beat 8
/// times; it grows from 64% to 115% and settles at full size.
@visibleForTesting
({Offset centre, double scale, double flap, double tilt}) landingAt(
  double t,
  Offset start,
  Offset end,
  Rect card,
) {
  t = t.clamp(0.0, 1.0);
  final c = card.center;
  final rx = card.width / 2 + 12, ry = card.height / 2 + 22;
  ({double r, double a}) polar(Offset p) {
    final x = (p.dx - c.dx) / rx, y = (p.dy - c.dy) / ry;
    return (r: math.sqrt(x * x + y * y), a: math.atan2(y, x));
  }

  double smooth(double a, double b) {
    final u = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  final s = polar(start), e = polar(end);
  // Up and over the top first (the angle falls on screen), at least 1 loop.
  final sweep = 2 * math.pi + (s.a - e.a) % (2 * math.pi);
  final ease = 0.5 - math.cos(math.pi * t) / 2;
  final a = s.a - sweep * ease;
  final r =
      s.r + (1 - s.r) * smooth(0, 0.22) + (e.r - 1) * smooth(0.72, _touchdown);
  final grow = math.sin(math.pi * t);
  return (
    centre: t >= _touchdown
        ? end
        : Offset(c.dx + rx * r * math.cos(a), c.dy + ry * r * math.sin(a)),
    scale: t >= _touchdown ? 1 : 0.64 + 0.36 * smooth(0, 0.3) + 0.15 * grow,
    flap: t >= _touchdown ? 1 : 1 - 0.42 * math.sin(math.pi * 8 * t).abs(),
    tilt: t >= _touchdown ? 0 : 0.14 * math.sin(a),
  );
}
