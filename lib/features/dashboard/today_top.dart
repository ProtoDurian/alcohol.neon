import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../theme/habit_colors.dart';
import '../../theme/raised_paper.dart';
import '../../widgets/wisp.dart';
import '../inbox/inbox_bell.dart';
import '../visit/visit_card.dart';
import '../visit/visit_controller.dart';
import 'circle_week.dart';
import 'day_sheet.dart' show SheetInk;

/// What the small sign says is left today, in words up to ten and digits
/// after: "one to go", "start here" on a new user's first day, "all done!".
String leftToGo({
  required int left,
  required int total,
  required bool firstDay,
}) {
  if (total == 0) return 'nothing due';
  if (left == 0) return 'all done!';
  if (firstDay && left == total) return 'start here';
  const words = [
    '',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
    'ten',
  ];
  return '${left < words.length ? words[left] : '$left'} to go';
}

/// The top of Today, layout E ("Wisp on a branch"), on the page's own
/// backdrop: the title, friends' faces and the inbox; then Wisp hanging
/// from a branch across the screen, looking at 2 paper signs on ropes.
/// The top sign is the visit streak ("Day 40", the butterfly lands on it
/// once a day) and opens the visit sheet; the small one says what is left
/// in words and opens the day sheet. Wisp swings while there is something
/// to do and naps once all is done, when both signs turn blue. Confetti
/// flies from the small sign once when the day turns done here; on a
/// perfect week's last habit the butterfly takes off from it instead
/// ([takeoff]).
class TodayTop extends StatefulWidget {
  /// Habits left today, and how many are due.
  final int left;
  final int total;

  /// Today's visit streak, once the visit is counted. The top sign shows
  /// from then on.
  final VisitGreeting? greeting;

  /// Null until zinc answers: no faces.
  final List<CircleMember>? friends;

  /// A saved Today from an earlier day: the small sign and the faces are
  /// dimmed and not tappable until today's arrives.
  final bool dim;

  /// Confetti when the day turns done. False on a perfect week's last
  /// habit: the butterfly's flight replaces it.
  final bool party;

  final ValueChanged<DaySection> onOpenDay;
  final VoidCallback onOpenVisit;

  /// On the small sign: where a perfect week's butterfly takes off.
  final GlobalKey? takeoff;

  /// The dev menu's demo ([VisitLanding.demo]).
  final bool demo;

  /// The inbox bell, which needs a signed-in session. Off in the dev menu.
  final bool inbox;

  const TodayTop({
    super.key,
    required this.left,
    required this.total,
    required this.greeting,
    required this.friends,
    required this.onOpenDay,
    required this.onOpenVisit,
    this.dim = false,
    this.party = true,
    this.takeoff,
    this.demo = false,
    this.inbox = true,
  });

  /// The branch area's height, from 6 above the header's bottom.
  static const limb = 182.0;

  @override
  State<TodayTop> createState() => _TodayTopState();
}

class _TodayTopState extends State<TodayTop>
    with SingleTickerProviderStateMixin {
  // At 1 when idle; runs 0 → 1 once when the day turns done here.
  late final AnimationController _party = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );
  final _limb = GlobalKey();
  final _wisp = GlobalKey();

  bool get _win => widget.total > 0 && widget.left == 0;

  // The branch, Wisp and both signs arrive together, so a sign never hangs
  // from nothing: once Wisp has loaded and the visit streak is known, or
  // [_grace] has passed without it (offline on a first open).
  bool _art = Wisp.loaded(WispPose.hanging);
  bool _waited = false;
  bool _shown = false;
  Timer? _grace;

  @override
  void initState() {
    super.initState();
    if (!_art) {
      void ready() {
        if (mounted) setState(() => _art = true);
      }

      Wisp.preload(
        WispPose.hanging,
      ).then((_) => ready(), onError: (_) => ready());
    }
    if (widget.greeting == null) {
      _grace = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _waited = true);
      });
    }
  }

  @override
  void didUpdateWidget(TodayTop old) {
    super.didUpdateWidget(old);
    final won = old.total > 0 && old.left == 0;
    if (!won &&
        _win &&
        widget.party &&
        !MediaQuery.of(context).disableAnimations) {
      _party.forward(from: 0);
    }
    if (old.party && !widget.party) _party.value = 1;
  }

  @override
  void dispose() {
    _grace?.cancel();
    _party.dispose();
    super.dispose();
  }

  /// Wisp's 284 wide, as in the mockup: the puppet's stage at 0.366 pt a
  /// unit, so his body matches the mockup's picture.
  static const _wispWidth = 284.0;

  /// Where the hanging puppet's own butterfly sits, as a share of Wisp's
  /// box: the landing lifts off from there.
  static const _bugAt = Offset(0.447, 0.517);

  Rect? _globalRect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = widget;
    final paper =
        theme.extension<Paper>() ??
        (theme.brightness == Brightness.dark ? Paper.skyDark : Paper.skyLight);
    final sign = _win ? Color.lerp(paper.glass, paper.pop, 0.6)! : paper.glass;
    final g = w.greeting;
    final shown = _shown = _shown || (_art && (g != null || _waited));
    final firstDay = g != null && g.count == 1 && g.streak.best <= 1;
    final words = leftToGo(left: w.left, total: w.total, firstDay: firstDay);
    final leftLabel = w.total == 0
        ? 'Nothing due today'
        : _win
        ? 'All done today'
        : '${w.left} habit${w.left == 1 ? '' : 's'} left today';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 4),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Today',
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 32,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
                _Dim(
                  dim: w.dim,
                  child: CircleFaces(
                    friends: w.friends,
                    onTap: () => w.onOpenDay(DaySection.circle),
                  ),
                ),
                if (w.inbox) ...[const SizedBox(width: 8), const InboxBell()],
              ],
            ),
          ),
        ),
        // The branch area overlaps the header by 6, as in the mockup.
        SizedBox(
          key: _limb,
          height: TodayTop.limb - 6,
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth;
              // The signs keep to the right edge; Wisp keeps half the
              // difference from the mockup's 390 wide phone, so his face
              // stays clear of the signs on a 375 wide one.
              final r = width - 390;
              final wispLeft = -27 + r / 2;
              final stack = Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -6,
                    height: _wispWidth / WispPose.hanging.aspect,
                    child: WispBranch(
                      wispLeft: wispLeft,
                      wispWidth: _wispWidth,
                    ),
                  ),
                  Positioned(
                    key: _wisp,
                    left: wispLeft,
                    top: -6,
                    width: _wispWidth,
                    child: Wisp(
                      _win ? WispClip.hangNap : WispClip.swing,
                      semanticLabel: null,
                      hide: const {...Wisp.butterfly, ...Wisp.branch},
                    ),
                  ),
                  Positioned(
                    left: 252 + r,
                    top: -6 + 33,
                    width: 124,
                    height: 112,
                    child: CustomPaint(
                      painter: _Ropes(
                        SheetInk.of(context).dash,
                        top: g != null,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 252 + r,
                    top: -6 + 66,
                    width: 124,
                    height: 58,
                    child: AnimatedOpacity(
                      opacity: g == null ? 0 : 1,
                      duration: GlassMotion.of(context, GlassMotion.fast),
                      // Built once shown, so the butterfly lands on a sign
                      // people can see.
                      child: g == null || !shown
                          ? const SizedBox.shrink()
                          : _VisitSign(
                              greeting: g,
                              color: sign,
                              demo: w.demo,
                              onTap: w.onOpenVisit,
                              around: () {
                                final limb = _globalRect(_limb);
                                return limb == null
                                    ? null
                                    : Rect.fromLTRB(
                                        limb.left + 16,
                                        limb.top - 6,
                                        limb.right - 16,
                                        limb.bottom,
                                      );
                              },
                              from: () {
                                final at = _globalRect(_wisp);
                                return at == null
                                    ? null
                                    : at.topLeft +
                                          Offset(
                                            at.width * _bugAt.dx,
                                            at.height * _bugAt.dy,
                                          );
                              },
                            ),
                    ),
                  ),
                  Positioned(
                    left: 262 + r,
                    top: -6 + 136,
                    width: 106,
                    height: 34,
                    child: _Dim(
                      dim: w.dim,
                      child: _Sign(
                        angle: -1.5,
                        color: sign,
                        label: leftLabel,
                        hint: 'Opens your day',
                        onTap: () => w.onOpenDay(DaySection.top),
                        child: Text(
                          words,
                          key: w.takeoff,
                          maxLines: 1,
                          softWrap: false,
                          style: _hand(context, 22),
                        ),
                      ),
                    ),
                  ),
                  // Thrown up from the small sign.
                  Positioned(
                    left: 262 + r + 53 - 160,
                    top: -6 + 136 + 17 - 300,
                    width: 320,
                    height: 300,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _party,
                        builder: (_, _) => _party.value >= 1
                            ? const SizedBox.shrink()
                            : CustomPaint(
                                painter: _ConfettiPainter(_party.value),
                              ),
                      ),
                    ),
                  ),
                ],
              );
              // Hidden from sight only: a screen reader can still read the
              // small sign while Wisp loads.
              return AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: GlassMotion.of(context, GlassMotion.fast),
                alwaysIncludeSemantics: true,
                child: stack,
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Wisp's handwriting on a sign: Gaegu Bold in the ink, words close.
TextStyle _hand(BuildContext context, double size) => TextStyle(
  fontFamily: 'Gaegu',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: 1.08,
  letterSpacing: 0,
  wordSpacing: -0.17 * size,
  color: Theme.of(context).colorScheme.onSurface,
);

/// The top sign: "Day N" with the butterfly on its top left corner, which
/// lands there on the first open of a day ([VisitLanding]). The number steps
/// to N as it lands. A longer number shrinks to fit; the sign never grows.
class _VisitSign extends StatelessWidget {
  final VisitGreeting greeting;
  final Color color;
  final bool demo;
  final VoidCallback onTap;
  final Rect? Function() around;
  final Offset? Function() from;
  const _VisitSign({
    required this.greeting,
    required this.color,
    required this.demo,
    required this.onTap,
    required this.around,
    required this.from,
  });

  @override
  Widget build(BuildContext context) => VisitLanding(
    greeting: greeting,
    demo: demo,
    markWidth: 34,
    flip: true,
    around: around,
    from: from,
    builder: (context, count, mark) => _Sign(
      angle: 1.5,
      color: color,
      label: 'Visit streak, day ${visitNumber(greeting.count)}',
      hint: 'Opens your visit streak',
      onTap: onTap,
      // The mark's own 2 px lift puts it at the mockup's 9 out, 21 up.
      corner: Positioned(left: -9, top: -19, child: mark),
      child: Text(
        'Day ${visitNumber(count)}',
        maxLines: 1,
        softWrap: false,
        style: _hand(context, 34),
      ),
    ),
  );
}

/// A paper sign on ropes: a small paper card, 13 round, a little crooked
/// ([angle] in degrees), its text centred and shrunk to fit.
class _Sign extends StatelessWidget {
  final double angle;
  final Color color;
  final String label;
  final String hint;
  final VoidCallback onTap;
  final Widget child;

  /// Something hung on its top left corner, such as the butterfly.
  final Widget? corner;

  const _Sign({
    required this.angle,
    required this.color,
    required this.label,
    required this.hint,
    required this.onTap,
    required this.child,
    this.corner,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: label,
    hint: hint,
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      scale: 0.96,
      onTap: onTap,
      child: Transform.rotate(
        angle: angle * math.pi / 180,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            PaperCard(
              color: color,
              radius: const BorderRadius.all(Radius.circular(13)),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: child),
              ),
            ),
            ?corner,
          ],
        ),
      ),
    ),
  );
}

/// The ropes from the branch to the top sign, and from it to the small
/// one, in the mockup's box (124 by 112, from 33 below the branch area's
/// top). Without the top sign, only the small sign's ropes, from the
/// branch.
class _Ropes extends CustomPainter {
  final Color color;
  final bool top;
  const _Ropes(this.color, {required this.top});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    if (top) {
      canvas
        ..drawLine(const Offset(22, 0), const Offset(20, 36), p)
        ..drawLine(const Offset(102, 0), const Offset(104, 36), p)
        ..drawLine(const Offset(34, 90), const Offset(34, 112), p)
        ..drawLine(const Offset(90, 90), const Offset(90, 112), p);
    } else {
      canvas
        ..drawLine(const Offset(34, 0), const Offset(34, 112), p)
        ..drawLine(const Offset(90, 0), const Offset(90, 112), p);
    }
  }

  @override
  bool shouldRepaint(_Ropes old) => old.color != color || old.top != top;
}

/// Dims [child] and takes its taps away while a saved Today shows.
class _Dim extends StatelessWidget {
  final bool dim;
  final Widget child;
  const _Dim({required this.dim, required this.child});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: dim,
    child: Opacity(opacity: dim ? 0.55 : 1, child: child),
  );
}

/// 28 paper pieces thrown up from the bottom middle of the box, in the
/// confetti colours: they rise, spread, fall and fade.
class _ConfettiPainter extends CustomPainter {
  final double t;
  const _ConfettiPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height);
    final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
    for (var k = 0; k < 28; k++) {
      // The same throw for a piece on every frame.
      final random = math.Random(k);
      final angle = -math.pi / 2 + (random.nextDouble() - 0.5) * 2.4;
      final speed = 150 + random.nextDouble() * 170;
      final rise = Curves.easeOut.transform(t) * speed;
      final at =
          origin +
          Offset(math.cos(angle) * rise, math.sin(angle) * rise + 150 * t * t);
      final paint = Paint()
        ..color = habitPalette[k % habitPalette.length].withValues(alpha: fade);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(random.nextDouble() * math.pi + t * (4 + k % 5))
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: 8, height: 4.5),
            const Radius.circular(1.5),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
