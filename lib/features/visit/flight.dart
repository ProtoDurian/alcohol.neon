import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/haptics.dart';
import 'visit_card.dart' show visitButterfly;

/// The open-wings picture, 640 px wide, so it stays sharp when big.
const flightOpen = AssetImage('assets/brand/butterfly_open.webp');

const _sideAspect = 122 / 105, _openAspect = 640 / 514;

/// The flight takes 1.3 s.
const flightLength = Duration(milliseconds: 1300);

/// The wings close to 24% by here, and the open picture takes over.
const _open = 160.0, _beat = 230.0, _end = 1300.0;

/// Smooth keyframes that never overshoot a key (the puppet's easing).
double _ease(List<List<double>> k, double t) {
  if (t <= k.first[0]) return k.first[1];
  if (t >= k.last[0]) return k.last[1];
  var i = 0;
  while (t >= k[i + 1][0]) {
    i++;
  }
  double slope(int j) => j < 0 || j >= k.length - 1
      ? 0
      : (k[j + 1][1] - k[j][1]) / (k[j + 1][0] - k[j][0]);
  double tangent(int j) {
    final a = slope(j - 1), b = slope(j);
    return a * b <= 0 ? 0 : (2 * a * b) / (a + b);
  }

  final h = k[i + 1][0] - k[i][0],
      u = (t - k[i][0]) / h,
      u2 = u * u,
      u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * k[i][1] +
      (u3 - 2 * u2 + u) * h * tangent(i) +
      (-2 * u3 + 3 * u2) * k[i + 1][1] +
      (u3 - u2) * h * tangent(i + 1);
}

/// Where the butterfly is at [ms] into the flight, on a screen [width] wide.
/// [from] is its centre on the count, in screen pixels. The keys are the
/// approved ones on a 376 px wide phone; x and width scale with the screen.
({Offset centre, double width, double turn, double flap, bool open}) flightAt(
  double ms,
  Offset from,
  double width,
) {
  final k = width / 376, sx = from.dx / k, sy = from.dy;
  final beat = (math.sin(math.pi * (ms - _open) / _beat)).abs();
  return (
    centre: Offset(
      k *
          _ease([
            [0, sx],
            [_open, sx + 6],
            [700, 186],
            [1000, 190],
            [_end, 200],
          ], ms),
      _ease([
        [0, sy],
        [260, sy - 24],
        [700, 272],
        [1000, 178],
        [_end, -230],
      ], ms),
    ),
    width:
        k *
        _ease([
          [0, 36],
          [_open, 40],
          [700, 140],
          [1000, 310],
          [_end, 430],
        ], ms),
    turn: _ease([
      [0, 0],
      [_open, 0],
      [300, 20],
      [700, 8],
      [1000, -6],
      [_end, -10],
    ], ms),
    flap: ms < _open ? 1 - 0.76 * ms / _open : 0.24 + 0.76 * beat,
    open: ms >= _open,
  );
}

/// The wing beats: each time the wings are fully open. About 5 in the
/// flight: 275, 505, 735, 965 and 1195 ms.
final wingBeats = [for (var t = _open + _beat / 2; t < _end; t += _beat) t];

/// How hard the tap on the wing beat at [ms] is, from 0.3 down: softer as he
/// flies away.
double beatStrength(double ms) => 0.3 - 0.22 * (ms / _end);

/// The perfect-week flight, drawn above the whole screen and ignoring taps:
/// the butterfly leaves the count, hops, swoops down to the middle, comes
/// at you and goes over the top. 1 medium buzz at lift-off, then a very
/// light tap on each wing beat while he is on screen.
class PerfectWeekFlight {
  PerfectWeekFlight._();

  /// Flies from [from] (the butterfly's centre, global) and removes itself.
  static void play(BuildContext context, Offset from, {VoidCallback? onDone}) {
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: _Flight(
          from: from,
          onDone: () {
            entry.remove();
            onDone?.call();
          },
        ),
      ),
    );
    overlay.insert(entry);
  }
}

class _Flight extends StatefulWidget {
  final Offset from;
  final VoidCallback onDone;
  const _Flight({required this.from, required this.onDone});

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: flightLength,
  );
  var _next = 0;

  @override
  void initState() {
    super.initState();
    Haptics.liftOff();
    _t
      ..addListener(_beats)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
  }

  /// A tap on each wing beat the frame has passed, while he is on screen.
  void _beats() {
    final ms = _t.value * _end;
    while (_next < wingBeats.length && ms >= wingBeats[_next]) {
      final at = wingBeats[_next++];
      final f = flightAt(at, widget.from, MediaQuery.sizeOf(context).width);
      if (f.centre.dy > 0) Haptics.wingTap(beatStrength(at));
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final f = flightAt(_t.value * _end, widget.from, width);
        final h = f.width / (f.open ? _openAspect : _sideAspect);
        return Stack(
          children: [
            Positioned(
              left: f.centre.dx - f.width / 2,
              top: f.centre.dy - h / 2,
              width: f.width,
              height: h,
              child: Transform.rotate(
                angle: f.turn * math.pi / 180,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.diagonal3Values(f.flap, 1, 1),
                  child: Image(
                    image: f.open ? flightOpen : visitButterfly,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Plays the perfect-week flight from Today's top block ("6 to go", then
/// "All done"), whose progress bar carries [takeoff]: the butterfly leaves
/// the middle of the bar, or the top of the screen when the block has
/// scrolled up out of sight (or out of the list). A screen on top (a sheet)
/// holds it until [context]'s screen is in front again. Reduce Motion: no
/// flight, only the lift-off buzz.
void flyPerfectWeek(BuildContext context, GlobalKey takeoff) {
  if (!context.mounted) return;
  if (MediaQuery.of(context).disableAnimations) {
    Haptics.liftOff();
    return;
  }
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
    Timer(
      const Duration(milliseconds: 300),
      () => flyPerfectWeek(context, takeoff),
    );
    return;
  }
  final box = takeoff.currentContext?.findRenderObject() as RenderBox?;
  PerfectWeekFlight.play(
    context,
    takeoffFrom(
      context,
      box != null && box.attached && box.hasSize ? box : null,
    ),
  );
}

/// The middle of [box] on screen, kept below the status bar; the top
/// middle of the screen without one.
Offset takeoffFrom(BuildContext context, RenderBox? box) {
  final pad = MediaQuery.paddingOf(context);
  final size = MediaQuery.sizeOf(context);
  final top = pad.top + 20;
  if (box == null) return Offset(size.width / 2, top);
  final at = box.localToGlobal(box.size.center(Offset.zero));
  return Offset(at.dx, at.dy.clamp(top, size.height - pad.bottom - 20));
}
