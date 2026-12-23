import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../theme/glass.dart';
import '../../theme/raised_paper.dart';
import '../../widgets/wisp.dart';
import '../dashboard/day_sheet.dart'
    show SheetInk, SheetSky, sheetGrain, sheetHand, showDaySheet;
import 'visit_card.dart';
import 'visit_controller.dart';
import 'visit_streak.dart';

/// Opens the visit streak sheet (look A): 1 calendar page with the number,
/// Wisp, and 1 line. Today's card and the Me row both open it. Swipe down
/// or tap outside to close it.
Future<void> showVisitSheet(BuildContext context) {
  HapticFeedback.selectionClick();
  final visits = context.read<VisitController>();
  visits.refresh();
  return showDaySheet(
    context,
    (ctx) => ListenableBuilder(
      listenable: visits,
      builder: (ctx, _) => VisitSheet(
        streak: visits.loading ? null : visits.streak,
        best: visits.best,
        offline: visits.greeting?.offline ?? false,
      ),
    ),
  );
}

/// What the sheet says, checked from the top: the first match wins.
enum VisitSheetState {
  loading,
  offline,
  back,
  newBest,
  dayOne,
  usual;

  static VisitSheetState of(VisitStreak? s, int best, {bool offline = false}) {
    if (s == null) return loading;
    if (offline) return VisitSheetState.offline;
    if (s.current == 1 && s.daysOff > 0) return back;
    if (s.current > 1 && s.current >= best) return newBest;
    if (s.current == 1) return dayOne;
    return usual;
  }

  /// The 1 line under the page.
  String line(int current) => switch (this) {
    loading => 'Getting your streak…',
    offline => 'Saved on this phone.',
    back => 'Welcome back! Day 1 again.',
    newBest => 'Your best yet!',
    _ => 'Come back tomorrow for day ${visitNumber(current + 1)}.',
  };

  /// Wisp's move: once for a new best or a return, then he daydreams.
  WispClip get clip => switch (this) {
    loading => WispClip.sleepy,
    newBest => WispClip.cheer,
    back => WispClip.wave,
    _ => WispClip.daydream,
  };
}

class VisitSheet extends StatefulWidget {
  /// Null while loading.
  final VisitStreak? streak;
  final int best;
  final bool offline;
  const VisitSheet({
    super.key,
    required this.streak,
    required this.best,
    this.offline = false,
  });

  @override
  State<VisitSheet> createState() => _VisitSheetState();
}

/// The flight: it waits, then flies from Wisp's hand to the number.
const _wait = Duration(milliseconds: 350), _fly = Duration(milliseconds: 2100);

class _VisitSheetState extends State<VisitSheet>
    with SingleTickerProviderStateMixin {
  late final _flight = AnimationController(vsync: this, duration: _wait + _fly);
  final _stage = GlobalKey();
  final _bug = GlobalKey();
  final _wisp = GlobalKey();

  /// Where the flight starts, from the butterfly's resting place.
  Offset? _from;
  bool _flown = false;

  /// Wisp's once-only move has played; he daydreams after it.
  bool _settled = false;

  bool get _calm => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _flight.addStatusListener((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  /// Once the number shows, starts the 1 flight of this open.
  void _measure() {
    if (!mounted || _flown || widget.streak == null) return;
    final stage = _stage.currentContext?.findRenderObject() as RenderBox?;
    final bug = _bug.currentContext?.findRenderObject() as RenderBox?;
    final wisp = _wisp.currentContext?.findRenderObject() as RenderBox?;
    if (stage == null || bug == null || wisp == null || !bug.hasSize) return;
    _flown = true;
    if (_calm) return;
    // His hand in the mirrored sitting Wisp, as on Today's card.
    final w = wisp.size.width;
    final hand = wisp.localToGlobal(
      Offset(w * (1 - 551 / 720), w * 290 / 720),
      ancestor: stage,
    );
    final rest = bug.localToGlobal(
      bug.size.center(Offset.zero),
      ancestor: stage,
    );
    setState(() => _from = hand - rest);
    _flight.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final ink = SheetInk.of(context);
    final mq = MediaQuery.of(context);
    final s = widget.streak;
    final state = VisitSheetState.of(s, widget.best, offline: widget.offline);
    final n = s?.current ?? 0;
    final clip = _settled || _calm && state != VisitSheetState.loading
        ? (state == VisitSheetState.loading
              ? WispClip.sleepy
              : WispClip.daydream)
        : state.clip;
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: 16, height: 1.35, color: ink.ink),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: CustomPaint(
          painter: SheetSky(ink.paper),
          child: DecoratedBox(
            decoration: const BoxDecoration(image: sheetGrain),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                math.max(34, mq.padding.bottom + 8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                  SizedBox(
                    key: _stage,
                    height: 286 + 6,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _under(ink, left: 18, top: 26, deg: 2),
                        _under(ink, left: 18, top: 29, deg: -.5),
                        Positioned(
                          left: 14,
                          top: 22,
                          child: Transform.rotate(
                            angle: -3 * math.pi / 180,
                            child: _page(ink, s == null ? null : n),
                          ),
                        ),
                        Positioned(
                          right: -14,
                          bottom: 0,
                          child: IgnorePointer(
                            child: TickerMode(
                              // Only 1 thing moves: he waits for it to land.
                              enabled: !_flight.isAnimating,
                              child: Transform.flip(
                                flipX: true,
                                child: Wisp(
                                  clip,
                                  key: _wisp,
                                  width: 196,
                                  semanticLabel: null,
                                  hide: Wisp.butterfly,
                                  onLoop: () {
                                    if (!_settled &&
                                        (clip == WispClip.cheer ||
                                            clip == WispClip.wave) &&
                                        mounted) {
                                      setState(() => _settled = true);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        state.line(n),
                        maxLines: 1,
                        softWrap: false,
                        style: sheetHand(
                          visitNumberSize(n + 1, VisitNumberAt.line),
                          color: ink.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 22),
                    child: Text(
                      s != null && widget.best > n
                          ? 'Best: ${visitDays(widget.best)}'
                          : '',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ink.link,
                      ),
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

  static const _leaf = BorderRadius.only(
    topLeft: Radius.circular(7),
    topRight: Radius.circular(7),
    bottomRight: Radius.circular(30),
    bottomLeft: Radius.circular(7),
  );

  Widget _under(
    SheetInk ink, {
    required double left,
    required double top,
    required double deg,
  }) => Positioned(
    left: left,
    top: top,
    child: Transform.rotate(
      angle: deg * math.pi / 180,
      child: Container(
        width: 214,
        height: 246,
        decoration: BoxDecoration(
          color: ink.under,
          borderRadius: _leaf,
          boxShadow: ink.low,
        ),
      ),
    ),
  );

  /// The calendar page: "Visit streak" on its header, the number and
  /// "days", with the butterfly on the number. [n] null while loading.
  Widget _page(SheetInk ink, int? n) {
    final long = n != null && n > 99;
    final number = Text(
      n == null ? '' : visitNumber(n),
      maxLines: 1,
      softWrap: false,
      style: sheetHand(
        visitNumberSize(n ?? 0, VisitNumberAt.page),
        color: ink.ink,
      ).copyWith(height: .86, wordSpacing: 0),
    );
    return Semantics(
      label: n == null
          ? 'Visit streak, loading'
          : 'Visit streak, ${visitDays(n)}',
      excludeSemantics: true,
      child: Container(
        width: 214,
        height: 246,
        decoration: BoxDecoration(
          color: ink.paper.glass,
          borderRadius: _leaf,
          boxShadow: ink.lift,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: _leaf,
                child: const Opacity(
                  opacity: .4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(image: sheetGrain),
                  ),
                ),
              ),
            ),
            Column(
              children: [
                Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ink.acc,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(7),
                    ),
                  ),
                  child: Text(
                    'Visit streak',
                    style: sheetHand(27, color: ink.onAcc),
                  ),
                ),
                const SizedBox(height: 22),
                // A box 129 high, so "days" never moves. The number shrinks
                // further only on narrow phones or with large text.
                SizedBox(
                  width: 214 - 2 * 16,
                  height: 129,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        // Room for the butterfly, so it is never clipped.
                        padding: EdgeInsets.only(
                          top: long ? 36 : 12,
                          left: long ? 24 : 38,
                          right: long ? 24 : 38,
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            number,
                            if (n != null)
                              Positioned(
                                // From 3 digits it sits on the last digit.
                                right: long ? -24 : -38,
                                top: long ? -36 : -12,
                                child: _butterfly(),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  n == null
                      ? ''
                      : n == 1
                      ? 'day'
                      : 'days',
                  style: sheetHand(36, color: ink.ink),
                ),
              ],
            ),
            for (final side in [true, false])
              Positioned(
                left: side ? 46 : null,
                right: side ? null : 46,
                top: -9,
                child: Container(
                  width: 8,
                  height: 22,
                  decoration: BoxDecoration(
                    color: ink.edge,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x59000000),
                        offset: Offset(0, 1),
                        blurRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The butterfly on the number. On this open's flight it lifts off
  /// Wisp's hand, makes 1 loop and lands, as the approved page draws it.
  Widget _butterfly() => AnimatedBuilder(
    key: _bug,
    animation: _flight,
    builder: (context, child) {
      final from = _from;
      final ms =
          (_flight.value * (_wait + _fly).inMilliseconds) -
          _wait.inMilliseconds;
      if (from == null || !_flight.isAnimating) return child!;
      final u = (ms / _fly.inMilliseconds).clamp(0.0, 1.0);
      final e = .5 - math.cos(math.pi * u) / 2, a = math.sin(math.pi * u);
      final th = 2 * math.pi * e;
      final x = from.dx * (1 - e) + 58 * a * math.sin(th);
      final y = from.dy * (1 - e) - 66 * a * (1 - math.cos(th)) / 1.4 - 24 * a;
      final flap = u == 1 ? 1.0 : 1 - .6 * math.sin(math.pi * 9 * u).abs();
      final s = u == 1 ? 1.0 : .7 + .3 * e + .25 * a;
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.translationValues(x, y, 0)
          ..rotateZ(10 * math.sin(th) * a * math.pi / 180)
          ..scaleByDouble(s * flap, s, 1, 1),
        child: child,
      );
    },
    child: const Image(image: visitButterfly, width: 54),
  );
}

/// The visit streak on Me: 1 small row with the number. It opens the same
/// sheet as Today's card. [days] null shows "…" while loading.
class VisitRow extends StatelessWidget {
  final int? days;
  final VoidCallback onTap;
  const VisitRow({super.key, required this.days, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = SheetInk.of(context);
    final t = GlassTokens.of(context);
    final glass = ink.paper.glass;
    final n = days;
    return Semantics(
      button: true,
      label: 'Visit streak, ${n == null ? 'loading' : visitDays(n)}',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        onTap: onTap,
        child: PaperCard(
          gradient: LinearGradient(
            begin: const Alignment(-0.9, -1),
            end: const Alignment(0.9, 1),
            stops: const [0.3, 1],
            colors: [glass, Color.lerp(glass, ink.pop, 0.6)!],
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: LayoutBuilder(
              builder: (context, box) {
                final half = box.maxWidth * 0.45;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Image(image: visitButterfly, width: 34),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Visit streak',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, color: ink.ink),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Its own width, so it sits by the chevron, and at most
                      // about half the row: it shrinks there with large text.
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: half),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            n == null ? '…' : visitDays(n),
                            style: sheetHand(
                              visitNumberSize(n ?? 0, VisitNumberAt.row),
                              color: ink.ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '›',
                        style: TextStyle(
                          fontSize: 22,
                          height: 1,
                          color: t.muted,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
