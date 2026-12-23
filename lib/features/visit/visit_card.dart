import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/haptics.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/wisp.dart';
import 'flight.dart';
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

/// The calendar mark and "Visit streak" label.
class VisitLegend extends StatelessWidget {
  final String label;
  final double size;
  const VisitLegend({super.key, this.label = 'Visit streak', this.size = 15});

  @override
  Widget build(BuildContext context) {
    final link = visitLink(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.event_available_rounded, size: size * 1.24, color: link),
        SizedBox(width: size * 0.38),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w600,
              color: link,
            ),
          ),
        ),
      ],
    );
  }
}

/// Wisp on the card. The session bootstrap preloads it, so the card never
/// appears without Wisp for a frame.
const visitWisp = AssetImage('assets/brand/wisp1.webp');

/// Wisp's butterfly, the visit streak's mark.
const visitButterfly = AssetImage('assets/brand/visit_butterfly.webp');

/// How long the butterfly flies on the first open of a day, from Wisp's
/// hand round the card to the count.
const visitLanding = Duration(milliseconds: 2500);

/// Today's visit card, option B "butterfly lands" with D's Gaegu count:
/// - Over [visitLanding]: Wisp's butterfly lifts off his hand, loops round
///   the card about 1½ times and lands on the count, drawn above the screen
///   so the card's corners never clip it. As it lands the count steps
///   N−1 → N (a first visit or a restart shows 1 at once).
/// - As it lands: 1 light haptic, if the phone allows it.
/// - Reduce Motion: the butterfly already sits on the count, 1 light haptic
///   on entry.
/// - A later open the same day ([VisitGreeting.counted]), or the card built
///   again on the first open (refresh, tab switch): the final state at once,
///   no haptic.
/// Wisp sits on the card, alive and mirrored so he faces the count, without
/// his own butterfly (it is the mark). He daydreams, and cheers once on the
/// first open of a day and when [cheers] ticks (all done). When [flight]
/// turns true (a perfect week), the butterfly flies out over the screen
/// ([PerfectWeekFlight]); the count stays without it until Today opens
/// again. Off screen, it waits until the card is next on screen. Reduce
/// Motion: no flight, only the lift-off buzz.
/// Tap opens the visit sheet. It can't be closed.
class VisitCard extends StatefulWidget {
  final VisitGreeting greeting;
  final VoidCallback onOpen;

  /// The local hour, for the hello line.
  final int hour;

  /// False on an empty Today, where Wisp waves by the first habit instead.
  final bool wisp;

  /// Ticks when the day's last habit is done here.
  final ValueListenable<int>? cheers;

  /// Set true when that habit finishes a perfect week. The card sets it
  /// false as the butterfly leaves, so a card built later (scrolled back)
  /// still flies.
  final ValueNotifier<bool>? flight;

  const VisitCard({
    super.key,
    required this.greeting,
    required this.onOpen,
    required this.hour,
    this.wisp = true,
    this.cheers,
    this.flight,
    this.demo = false,
  });

  /// The dev menu's demo card: it plays the landing on every first build and
  /// never marks today's landing as played.
  final bool demo;

  // The day the draw-in last played. It outlives the card, so a remount on
  // the same open never buzzes twice.
  static DateTime? _played;

  @visibleForTesting
  static void resetPlayed() => _played = null;

  @override
  State<VisitCard> createState() => _VisitCardState();
}

class _VisitCardState extends State<VisitCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: visitLanding,
  );
  final _wisp = GlobalKey();
  final _mark = GlobalKey();

  /// The landing flight, above the screen while it flies.
  OverlayEntry? _landing;
  Timer? _buzz;
  bool _started = false;
  WispClip _clip = WispClip.daydream;

  /// The butterfly flew out on a perfect week; its place stays.
  bool _gone = false;

  /// A flight waiting for the card to be on screen.
  ScrollPosition? _waiting;

  @override
  void initState() {
    super.initState();
    widget.cheers?.addListener(_cheer);
    widget.flight?.addListener(_fly);
    if (widget.flight?.value ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fly());
    }
  }

  @override
  void didUpdateWidget(VisitCard old) {
    super.didUpdateWidget(old);
    if (old.cheers != widget.cheers) {
      old.cheers?.removeListener(_cheer);
      widget.cheers?.addListener(_cheer);
    }
    if (old.flight != widget.flight) {
      old.flight?.removeListener(_fly);
      widget.flight?.addListener(_fly);
    }
  }

  bool get _still => MediaQuery.of(context).disableAnimations;

  void _cheer() {
    if (mounted && widget.wisp && !_still) {
      setState(() => _clip = WispClip.cheer);
    }
  }

  void _fly() {
    if (!mounted || _gone || !(widget.flight?.value ?? false)) return;
    if (_still) {
      widget.flight!.value = false;
      Haptics.liftOff();
      return;
    }
    if (_onScreen()) return _takeOff();
    _waiting?.removeListener(_whenShown);
    _waiting = Scrollable.maybeOf(context)?.position?..addListener(_whenShown);
  }

  /// The scroll moved: once the frame has laid the card out, fly if it is
  /// on screen.
  void _whenShown() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _waiting == null || !_onScreen()) return;
    _waiting?.removeListener(_whenShown);
    _waiting = null;
    _takeOff();
  });

  RenderBox? get _markBox =>
      _mark.currentContext?.findRenderObject() as RenderBox?;

  /// The whole butterfly is on screen, on the screen in front.
  bool _onScreen() {
    final box = _markBox;
    if (box == null ||
        !box.hasSize ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    final top = box.localToGlobal(Offset.zero).dy;
    final pad = MediaQuery.paddingOf(context);
    return top >= pad.top &&
        top + box.size.height <= MediaQuery.sizeOf(context).height - pad.bottom;
  }

  void _takeOff() {
    final box = _markBox;
    if (box == null) return;
    final from = box.localToGlobal(_Butterfly.centre);
    setState(() => _gone = true);
    widget.flight?.value = false;
    PerfectWeekFlight.play(context, from);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final day = widget.greeting.streak.today;
    if (widget.greeting.counted || (!widget.demo && VisitCard._played == day)) {
      _t.value = 1;
      return;
    }
    if (!widget.demo) VisitCard._played = day;
    if (MediaQuery.of(context).disableAnimations) {
      _t.value = 1;
      HapticFeedback.lightImpact();
      return;
    }
    if (widget.wisp) _clip = WispClip.cheer;
    // Flies once the first frame has placed Wisp and the count.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _landing = OverlayEntry(
        builder: (_) => IgnorePointer(
          child: AnimatedBuilder(animation: _t, builder: _landingFrame),
        ),
      );
      Overlay.of(context, rootOverlay: true).insert(_landing!);
      _t.forward().whenCompleteOrCancel(_endLanding);
    });
    _buzz = Timer(visitLanding, HapticFeedback.lightImpact);
  }

  void _endLanding() {
    _landing?.remove();
    _landing = null;
  }

  /// The landing butterfly at this frame, placed from where the card, Wisp
  /// and the count are now, so a scroll during the flight never moves its
  /// landing spot.
  Widget _landingFrame(BuildContext context, Widget? _) {
    final card = this.context.findRenderObject() as RenderBox?;
    final mark = _mark.currentContext?.findRenderObject() as RenderBox?;
    if (_t.isCompleted ||
        card == null ||
        mark == null ||
        !card.hasSize ||
        !mark.hasSize) {
      return const SizedBox.shrink();
    }
    final rect = card.localToGlobal(Offset.zero) & card.size;
    final wisp = _wisp.currentContext?.findRenderObject() as RenderBox?;
    final start = wisp != null && wisp.hasSize
        ? wisp.localToGlobal(_handAt)
        : Offset(rect.right - 40, rect.center.dy);
    final end = mark.localToGlobal(_Butterfly.centre + const Offset(0, -2));
    final f = landingAt(_t.value, start, end, rect);
    return Stack(
      children: [
        Positioned(
          left: f.centre.dx - _Butterfly.centre.dx,
          top: f.centre.dy - _Butterfly.centre.dy,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..rotateZ(f.tilt)
              ..scaleByDouble(f.scale * f.flap, f.scale, 1, 1),
            child: const Image(
              image: visitButterfly,
              width: 36,
              height: 31,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ],
    );
  }

  /// Where the sitting puppet's butterfly rests on his hand, in the
  /// mirrored 126 px Wisp.
  static const _handAt = Offset(126 * (1 - 551 / 720), 126 * 290 / 720);

  @override
  void dispose() {
    widget.cheers?.removeListener(_cheer);
    widget.flight?.removeListener(_fly);
    _waiting?.removeListener(_whenShown);
    // Gone early: no buzz.
    _buzz?.cancel();
    _endLanding();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.greeting;
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final paper = theme.extension<Paper>();
    final glass = paper?.glass ?? t.strongFill;
    final pop = paper?.pop ?? t.accent;
    return Semantics(
      container: true,
      label: '${g.legend}, ${visitDays(g.count)}. ${g.subtitle(widget.hour)}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 110),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: const Alignment(-0.9, -1),
              end: const Alignment(0.9, 1),
              stops: const [0.3, 1],
              colors: [glass, Color.lerp(glass, pop, 0.27)!],
            ),
          ),
          child: Stack(
            children: [
              if (widget.wisp)
                Positioned(
                  key: _wisp,
                  right: 8,
                  bottom: -5,
                  width: 126,
                  height: 126,
                  child: Transform.flip(
                    flipX: true,
                    child: Wisp(
                      _clip,
                      width: 126,
                      semanticLabel: null,
                      hide: Wisp.butterfly,
                      onLoop: () {
                        if (_clip == WispClip.cheer && mounted) {
                          setState(() => _clip = WispClip.daydream);
                        }
                      },
                    ),
                  ),
                ),
              // Grows with larger text, so it never clips.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 110),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: widget.onOpen,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 11, 130, 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            VisitLegend(label: g.legend),
                            const SizedBox(height: 4),
                            ExcludeSemantics(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedBuilder(
                                      animation: _t,
                                      builder: (context, _) => _Count(
                                        n: _t.value < _touchdown
                                            ? g.from
                                            : g.count,
                                        widest: g.count,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    AnimatedBuilder(
                                      key: _mark,
                                      animation: _t,
                                      // Hidden while the landing flies
                                      // above the screen.
                                      builder: (context, _) => Opacity(
                                        opacity: _gone || !_t.isCompleted
                                            ? 0
                                            : 1,
                                        child: const _Butterfly(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              g.subtitle(widget.hour),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.3,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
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

/// Wisp's butterfly resting on the count: its own layer, so it can also
/// fly off later.
class _Butterfly extends StatelessWidget {
  const _Butterfly();

  /// The butterfly's centre in its slot, after the 2 px lift.
  static const centre = Offset(18, 13.5);

  @override
  Widget build(BuildContext context) => Transform.translate(
    // Sits a little high, on the count's x-height.
    offset: const Offset(0, -2),
    child: const Image(
      image: visitButterfly,
      width: 36,
      height: 31,
      fit: BoxFit.contain,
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
