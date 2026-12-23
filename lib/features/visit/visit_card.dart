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

/// "N days" for the visit streak.
String visitDays(int n) => n == 1 ? '1 day' : '$n days';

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

/// The visit card's Wisp, with his butterfly cut out: it sits on the count.
/// Drawn mirrored, so he faces it.
const visitCardWisp = AssetImage('assets/brand/visit_wisp.webp');

/// Wisp's butterfly, the visit streak's mark.
const visitButterfly = AssetImage('assets/brand/visit_butterfly.webp');

/// Today's visit card, option B "butterfly lands" with D's Gaegu count:
/// - 0–600 ms: Wisp's butterfly flies from his hand to the count, in a
///   small arc with 3 wing beats, growing from 64% to full size. At 250 ms
///   the count steps N−1 → N (a first visit or a restart shows 1 at once).
/// - 600 ms, as it lands: 1 light haptic, if the phone allows it.
/// - Reduce Motion: the butterfly already sits on the count, 1 light haptic
///   on entry.
/// - A later open the same day ([VisitGreeting.counted]), or the card built
///   again on the first open (refresh, tab switch): the final state at once,
///   no haptic.
/// Tap opens the visit sheet. It can't be closed.
class VisitCard extends StatefulWidget {
  final VisitGreeting greeting;
  final VoidCallback onOpen;

  /// The local hour, for the hello line.
  final int hour;

  const VisitCard({
    super.key,
    required this.greeting,
    required this.onOpen,
    required this.hour,
  });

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
  static const _flight = Duration(milliseconds: 600);
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: _flight,
  );
  final _wisp = GlobalKey();
  final _mark = GlobalKey();

  /// Where the butterfly starts, from its resting place: Wisp's hand.
  Offset _hand = Offset.zero;
  Timer? _buzz;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final day = widget.greeting.streak.today;
    if (widget.greeting.counted || VisitCard._played == day) {
      _t.value = 1;
      return;
    }
    VisitCard._played = day;
    if (MediaQuery.of(context).disableAnimations) {
      _t.value = 1;
      HapticFeedback.lightImpact();
      return;
    }
    // Flies once the first frame has placed Wisp and the count.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final wisp = _wisp.currentContext?.findRenderObject() as RenderBox?;
      final mark = _mark.currentContext?.findRenderObject() as RenderBox?;
      if (wisp != null && mark != null && wisp.hasSize && mark.hasSize) {
        // The butterfly's spot in Wisp's art, and the butterfly's centre.
        _hand =
            mark.globalToLocal(wisp.localToGlobal(const Offset(14.8, 6.2))) -
            _Butterfly.centre;
      }
      _t.forward();
    });
    _buzz = Timer(_flight, HapticFeedback.lightImpact);
  }

  @override
  void dispose() {
    // Gone early: no buzz.
    _buzz?.cancel();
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
              Positioned(
                key: _wisp,
                right: 34,
                bottom: 6,
                width: 92,
                height: 96,
                child: ExcludeSemantics(
                  child: Transform.flip(
                    flipX: true,
                    child: const Image(
                      image: visitCardWisp,
                      fit: BoxFit.contain,
                    ),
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
                                        n: _t.value * 600 < 250
                                            ? g.from
                                            : g.count,
                                        widest: g.count,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    AnimatedBuilder(
                                      key: _mark,
                                      animation: _t,
                                      builder: (context, _) => _Butterfly(
                                        flight: _t.value,
                                        from: _hand,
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

  static Widget _text(BuildContext context, int n) => Text(
    n == 1 ? '1 day' : '$n days',
    maxLines: 1,
    softWrap: false,
    style: TextStyle(
      fontFamily: 'Gaegu',
      fontSize: 42,
      height: 36.5 / 42,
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

/// Wisp's butterfly on the count: its own layer, so it can also fly off
/// later. [flight] runs 0 → 1 from Wisp's hand ([from], relative to its
/// resting place) to the count, along a small arc with 3 wing beats,
/// growing from 64% to full size. At 1 it rests.
class _Butterfly extends StatelessWidget {
  final double flight;
  final Offset from;
  const _Butterfly({required this.flight, required this.from});

  /// The butterfly's centre in its slot, after the 2 px lift.
  static const centre = Offset(18, 13.5);

  // The pivot: the butterfly's body, low on the left.
  static const _pivot = Offset(36 * 0.32, 31 * 0.8);

  @override
  Widget build(BuildContext context) {
    final t = flight.clamp(0.0, 1.0);
    final e = 1 - math.pow(1 - t, 2.2).toDouble();
    final q = 1 - e;
    final arc = math.sin(math.pi * e);
    final beat = t < 1 ? 0.42 * math.sin(math.pi * 3 * t).abs() : 0.0;
    final scale = 1 - 0.36 * q;
    final m = Matrix4.identity()
      ..translateByDouble(from.dx * q, from.dy * q - 16 * arc, 0, 1)
      ..rotateZ(10 * math.pi / 180 * arc)
      ..scaleByDouble(scale * (1 - beat), scale, 1, 1);
    return Transform.translate(
      // Sits a little high, on the count's x-height.
      offset: const Offset(0, -2),
      child: Transform(
        transform: m,
        origin: _pivot,
        child: const Image(
          image: visitButterfly,
          width: 36,
          height: 31,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
