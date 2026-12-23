import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'colour_setting.dart';

/// The frosted-glass look shared by the Today screen and its chrome.
///
/// Two kinds of glass, so it stays smooth on older Android GPUs:
/// - [Glass] with `blur: false` (the default) is a translucent fill over the
///   [AmbientBackdrop]. The backdrop only drifts slowly, so the fill reads
///   as frosted glass without a per-frame blur.
/// - [Glass] with `blur: true` samples and blurs whatever is behind it. Use it
///   only where content scrolls underneath: the top bar, the tab bar, sheets.
class GlassTokens {
  final Color fill;
  final Color strongFill;
  final Color highlight;
  final Color edge;
  final Color separator;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color track;

  const GlassTokens._({
    required this.fill,
    required this.strongFill,
    required this.highlight,
    required this.edge,
    required this.separator,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.track,
  });

  static const _dark = GlassTokens._(
    fill: Color(0x801C1C1E),
    strongFill: Color(0xB81C1C1E),
    highlight: Color(0x1AFFFFFF),
    edge: Color(0x1AFFFFFF),
    separator: Color(0x1AFFFFFF),
    muted: Color(0x9EEBEBF5),
    accent: Color(0xFF34D399),
    onAccent: Color(0xFF052E1B),
    track: Color(0x1FFFFFFF),
  );

  static const _light = GlassTokens._(
    fill: Color(0x8CFFFFFF),
    strongFill: Color(0xC7FFFFFF),
    highlight: Color(0xE6FFFFFF),
    edge: Color(0x0F000000),
    separator: Color(0x243C3C43),
    muted: Color(0x9E3C3C43),
    accent: Color(0xFF006B4C),
    onAccent: Colors.white,
    track: Color(0x14000000),
  );

  /// The tokens for the current theme, with its accent: the colour the user
  /// chose on Me (`tertiary`).
  static GlassTokens of(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = scheme.brightness == Brightness.dark ? _dark : _light;
    // Paper: its own warm glass and muted text.
    final paper = theme.extension<Paper>();
    if (paper != null) {
      return GlassTokens._(
        fill: paper.glass.withValues(alpha: 0.81),
        strongFill: paper.glass.withValues(alpha: 0.88),
        highlight: base.highlight,
        edge: base.edge,
        separator: base.separator,
        muted: paper.muted,
        accent: scheme.tertiary,
        onAccent: scheme.onTertiary,
        track: base.track,
      );
    }
    if (scheme.tertiary == base.accent && scheme.onTertiary == base.onAccent) {
      return base;
    }
    return GlassTokens._(
      fill: base.fill,
      strongFill: base.strongFill,
      highlight: base.highlight,
      edge: base.edge,
      separator: base.separator,
      muted: base.muted,
      accent: scheme.tertiary,
      onAccent: scheme.onTertiary,
      track: base.track,
    );
  }
}

/// Shared motion: one spring-like curve and two durations, so every
/// transition on the screen feels the same.
class GlassMotion {
  static const curve = Cubic(0.22, 1, 0.36, 1);
  static const fast = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 480);

  /// Honors the system Reduce Motion setting.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.of(context).disableAnimations ? Duration.zero : d;
}

/// Two soft glows in the chosen accent and a faint violet one behind the
/// glass, as the Cover spec sets them. Painted with radial gradients, so it costs no blur pass. The glows drift
/// and breathe once every 40 seconds; they hold still under Reduce Motion.
class AmbientBackdrop extends StatefulWidget {
  final Widget child;

  /// Glows in this colour instead of the chosen accent, and the glass sky
  /// even when the colour has a Paper look.
  final Color? accent;

  /// Extra glows painted under the accent ones.
  final List<Glow> glows;

  const AmbientBackdrop({
    super.key,
    required this.child,
    this.accent,
    this.glows = const [],
  });

  /// Off under `flutter test`, where an endless drift would keep
  /// `pumpAndSettle` from ever settling.
  static bool drifts = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  )..addListener(_step);

  // The glows move under a pixel per frame, so 15 repaints a second look the
  // same as 60 and keep the blurred bars above them cheap on older phones.
  final _phase = ValueNotifier<double>(0);
  int _lastStep = -1;
  void _step() {
    final step = (_drift.value * 600).floor();
    if (step == _lastStep) return;
    _lastStep = step;
    _phase.value = _drift.value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AmbientBackdrop.drifts || MediaQuery.of(context).disableAnimations) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paper = Theme.of(context).extension<Paper>();
    if (paper != null && widget.accent == null) {
      return PaperBackdrop(paper: paper, child: widget.child);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF0A0A0A) : const Color(0xFFF2F2F7),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.glows.isNotEmpty)
            CustomPaint(painter: _EllipseGlowPainter(widget.glows)),
          RepaintBoundary(
            child: CustomPaint(
              painter: _GlowPainter(
                dark: dark,
                accent: widget.accent ?? Theme.of(context).colorScheme.tertiary,
                drift: _phase,
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// The Paper background: a solid page, a warm glow low on the left, a cool
/// one top right, and a faint tiled grain. It holds still.
class PaperBackdrop extends StatelessWidget {
  final Paper paper;
  final Widget child;
  const PaperBackdrop({super.key, required this.paper, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: paper.background),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, 0.44),
                radius: 0.9,
                colors: [paper.warmGlow, paper.warmGlow.withValues(alpha: 0)],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.96, -0.58),
                radius: 0.8,
                colors: [paper.coolGlow, paper.coolGlow.withValues(alpha: 0)],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/brand/grain.png'),
                repeat: ImageRepeat.repeat,
                scale: 2,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// A still glow: [color] at [at] on the screen, fading out to the edge of an
/// ellipse [size] across.
typedef Glow = ({Alignment at, Size size, Color color});

class _EllipseGlowPainter extends CustomPainter {
  final List<Glow> glows;
  _EllipseGlowPainter(this.glows);

  @override
  void paint(Canvas canvas, Size size) {
    for (final g in glows) {
      // A circle gradient, stretched sideways into the ellipse.
      final r = g.size.height / 2;
      final circle = Rect.fromCircle(center: Offset.zero, radius: r);
      final c = g.at.withinRect(Offset.zero & size);
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..scale(g.size.width / g.size.height, 1)
        ..drawCircle(
          Offset.zero,
          r,
          Paint()
            ..shader = RadialGradient(
              colors: [g.color, g.color.withValues(alpha: 0)],
            ).createShader(circle),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_EllipseGlowPainter old) => old.glows != glows;
}

class _GlowPainter extends CustomPainter {
  final bool dark;
  final Color accent;
  final ValueListenable<double> drift;
  _GlowPainter({required this.dark, required this.accent, required this.drift})
    : super(repaint: drift);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Each glow wanders a little around its spot, out of step with the others.
    // It fades from [a] at its centre to nothing at radius [r].
    void glow(Offset at, double r, Color color, double a, int i) {
      final k = drift.value * 2 * math.pi + i * 1.7;
      final c = at.translate(
        0.08 * w * math.sin(k),
        0.06 * h * math.cos(k * 0.8),
      );
      r *= 1 + 0.08 * math.sin(k * 1.3);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: a),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawCircle(c, r, paint);
    }

    glow(Offset(w * 0.15, h * 0.13), 330, accent, dark ? 0.16 : 0.12, 0);
    glow(Offset(w * 0.95, h * 0.53), 300, accent, dark ? 0.09 : 0.06, 1);
    glow(Offset(w * 0.3, h), 300, const Color(0xFF7C3AED), 0.05, 2);
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.dark != dark || old.accent != accent || old.drift != drift;
}

/// A rounded glass surface. See [GlassTokens] for when to pass `blur: true`.
class Glass extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final bool strong;

  /// Lifts the surface off the background: a wide, faint shadow and a light
  /// top edge, the way iOS and Material 3 cards show depth.
  final bool soft;

  const Glass({
    super.key,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(22)),
    this.padding = EdgeInsets.zero,
    this.blur = false,
    this.strong = false,
    this.soft = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: strong ? t.strongFill : t.fill,
        borderRadius: radius,
        border: Border.all(color: t.edge, width: 0.5),
      ),
      position: DecorationPosition.background,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: soft ? softSheen(dark, radius) : const BoxDecoration(),
        child: Padding(padding: padding, child: child),
      ),
    );
    final clipped = ClipRRect(
      borderRadius: radius,
      child: blur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: surface,
            )
          : surface,
    );
    if (!soft) return clipped;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [softShadow(dark)],
      ),
      child: clipped,
    );
  }
}

/// The soft depth's shadow: wide and faint, a little below the surface.
BoxShadow softShadow(bool dark) => BoxShadow(
  color: Colors.black.withValues(alpha: dark ? 0.5 : 0.1),
  blurRadius: 24,
  offset: const Offset(0, 10),
  spreadRadius: -10,
);

/// The soft depth's light top edge: a thin highlight where light would catch
/// the glass, fading out within a few pixels.
BoxDecoration softSheen(bool dark, BorderRadius radius) => BoxDecoration(
  borderRadius: radius,
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0, 0.06],
    colors: [
      Colors.white.withValues(alpha: dark ? 0.09 : 0.55),
      Colors.white.withValues(alpha: 0),
    ],
  ),
);

/// A progress ring that animates to [value] (0 to 1) with [GlassMotion].
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;

  /// Defaults to [GlassTokens.track], which is too faint on a small ring.
  final Color? track;
  final Widget? child;

  const ProgressRing({
    super.key,
    required this.value,
    this.size = 40,
    this.stroke = 4,
    this.track,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: GlassMotion.of(context, GlassMotion.slow),
      curve: GlassMotion.curve,
      builder: (context, v, _) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(v, stroke, track ?? t.track, t.accent),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final double stroke;
  final Color track;
  final Color fill;
  const _RingPainter(this.value, this.stroke, this.track, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 6.2832, false, paint..color = track);
    if (value > 0) {
      canvas.drawArc(rect, -1.5708, 6.2832 * value, false, paint..color = fill);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.track != track || old.fill != fill;
}

/// Fades and lifts its child in once, [index] steps after the first, so a
/// screen's sections arrive one after another instead of all at once.
class Appear extends StatefulWidget {
  final int index;
  final Widget child;

  /// [child] is a sliver: it fades in without the slide.
  final bool sliver;
  const Appear({
    super.key,
    this.index = 0,
    this.sliver = false,
    required this.child,
  });

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  // The stagger is a lead-in inside one controller (no timers), capped so
  // long lists don't wait.
  late final int _lead = 50 * widget.index.clamp(0, 6);
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: GlassMotion.slow + Duration(milliseconds: _lead),
  );
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: Interval(
      _lead / (_c.duration!.inMilliseconds),
      1,
      curve: GlassMotion.curve,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.sliver
      ? SliverFadeTransition(opacity: _a, sliver: widget.child)
      : FadeTransition(
          opacity: _a,
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, child) => Transform.translate(
              offset: Offset(0, 14 * (1 - _a.value)),
              child: child,
            ),
            child: widget.child,
          ),
        );
}

/// Shrinks slightly while pressed, the way iOS buttons and cards respond.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.97,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: GlassMotion.of(context, GlassMotion.fast),
        curve: GlassMotion.curve,
        child: widget.child,
      ),
    );
  }
}
