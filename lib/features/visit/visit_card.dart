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

/// Today's visit card, from the approved v1 spec:
/// - 0–500 ms: the tick draws left to right; at 250 ms the count steps
///   N−1 → N (a first visit or a restart shows 1 at once).
/// - 500 ms: 1 light haptic, if the phone allows it.
/// - 500–800 ms: the tick pops to 112% at 620 ms with a soft glow, then
///   settles.
/// - Reduce Motion: the final count and tick at once, no pop or glow, 1 light
///   haptic on entry.
/// Wisp never moves. Tap opens the visit sheet; × or a sideways swipe closes.
class VisitCard extends StatefulWidget {
  final VisitGreeting greeting;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  /// The local hour, for the hello line.
  final int hour;

  const VisitCard({
    super.key,
    required this.greeting,
    required this.onOpen,
    required this.onClose,
    required this.hour,
  });

  @override
  State<VisitCard> createState() => _VisitCardState();
}

class _VisitCardState extends State<VisitCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  Timer? _buzz;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _t.value = 1;
      HapticFeedback.lightImpact();
    } else {
      _t.forward();
      _buzz = Timer(
        const Duration(milliseconds: 500),
        HapticFeedback.lightImpact,
      );
    }
  }

  @override
  void dispose() {
    // Closed early: no buzz.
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
    return Dismissible(
      key: const ValueKey('visit-card'),
      direction: DismissDirection.horizontal,
      onDismissed: (_) => widget.onClose(),
      child: Semantics(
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
                  right: 34,
                  bottom: 6,
                  width: 92,
                  height: 96,
                  child: const ExcludeSemantics(
                    child: Image(image: visitWisp, fit: BoxFit.contain),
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
                                  child: AnimatedBuilder(
                                    animation: _t,
                                    builder: (context, _) => _Count(
                                      ms: _t.value * 800,
                                      from: g.from,
                                      to: g.count,
                                    ),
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
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: 'Close visit card',
                    onPressed: widget.onClose,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "N days" and the tick seal at [ms] into the animation.
class _Count extends StatelessWidget {
  final double ms;
  final int from;
  final int to;
  const _Count({required this.ms, required this.from, required this.to});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final n = ms < 250 ? from : to;
    final draw = math.min(1.0, ms / 500);
    // 0 → 1 between 500 and 620 ms, back to 0 by 800 ms, eased.
    final pop = ms < 500
        ? 0.0
        : ms < 620
        ? (ms - 500) / 120
        : math.max(0.0, (800 - ms) / 180);
    final ease = 0.5 - 0.5 * math.cos(math.pi * pop);
    final style = TextStyle(
      fontSize: 32,
      height: 1.14,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.8,
      color: Theme.of(context).colorScheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$n',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: n == 1 ? ' day' : ' days'),
            ],
          ),
          style: style,
        ),
        const SizedBox(width: 12),
        Transform.scale(
          scale: 1 + 0.12 * ease,
          child: Container(
            width: 29,
            height: 29,
            decoration: BoxDecoration(
              color: t.accent,
              shape: BoxShape.circle,
              boxShadow: [
                if (ease > 0)
                  BoxShadow(
                    color: t.accent.withValues(alpha: 0.55 * ease),
                    blurRadius: 9,
                    spreadRadius: 4,
                  ),
              ],
            ),
            child: CustomPaint(painter: _Tick(draw, t.onAccent)),
          ),
        ),
      ],
    );
  }
}

/// The tick, drawn left to right up to [progress].
class _Tick extends CustomPainter {
  final double progress;
  final Color color;
  _Tick(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    // The spec's path, M4 12.5 9.2 18 20 6 on a 24 box, at 78% of the seal.
    final s = size.width * 0.78 / 24;
    final o = Offset(size.width * 0.11, size.height * 0.11);
    final path = Path()
      ..moveTo(o.dx + 4 * s, o.dy + 12.5 * s)
      ..lineTo(o.dx + 9.2 * s, o.dy + 18 * s)
      ..lineTo(o.dx + 20 * s, o.dy + 6 * s);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Tick old) =>
      old.progress != progress || old.color != color;
}
