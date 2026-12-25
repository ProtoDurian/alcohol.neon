import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/glass.dart';
import 'day_sheet.dart' show SheetInk;
import 'tag_check_in_sheet.dart' show TagGlyph;

/// Which of the 3 pencil circles a habit gets. It comes from the habit's id,
/// so a row keeps its circle.
int pencilShape(String? id) =>
    id == null ? 0 : id.codeUnits.fold(0, (a, b) => a + b) % 3;

/// The habit tick, B.1 "Pencil on paper": a pencil circle on a soft paper
/// disc. To do, the disc is raised; pressed, saving and done it sits 1 px
/// down. Done fills it with a blue wash, a shade at the top and a hand tick.
/// Drawn on a 48 grid at [size].
class PencilTick extends StatelessWidget {
  /// From [pencilShape].
  final int shape;
  final double size;

  /// A tag habit: the tag in the empty circle.
  final bool tag;

  /// 0 raised, 1 pressed in.
  final double press;

  /// Null until done, then how far the done animation has run, 0 to 1
  /// (550 ms).
  final double? ink;

  /// Saving for more than 300 ms: the line fades to 30% and the arc shows.
  final bool saving;

  /// The arc's turn, 0 to 1.
  final double spin;

  const PencilTick({
    super.key,
    required this.shape,
    this.size = 48,
    this.tag = false,
    this.press = 0,
    this.ink,
    this.saving = false,
    this.spin = 0,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final ink = SheetInk.of(context);
    final k = size / 48;
    return SizedBox.square(
      dimension: size,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.translationValues(0, press * k, 0)
          ..scaleByDouble(1 - .03 * press, 1 - .03 * press, 1, 1),
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(size),
              painter: _PencilPainter(
                shape: shape,
                press: press,
                ink: this.ink,
                saving: saving,
                spin: spin,
                dark: ink.dark,
                line: t.accent,
                wash: ink.pop,
              ),
            ),
            if (tag && this.ink == null && !saving)
              TagGlyph(size: 20 * k, color: t.accent),
          ],
        ),
      ),
    );
  }
}

/// A skipped or frozen day: a flat 1.5 px pencil circle with no disc, and a
/// skip mark or a snowflake, in the sheets' muted ink.
class PencilMark extends StatelessWidget {
  final int shape;
  final bool frozen;
  const PencilMark({super.key, required this.shape, required this.frozen});

  static const _skip =
      '<svg viewBox="0 0 48 48"><path fill="#000" d="M16.5 17.2v13.6c0 .9 1 '
      '1.4 1.7.9l9.3-6.8c.6-.4.6-1.3 0-1.7l-9.3-6.8c-.7-.6-1.7-.1-1.7.8zM29.5 '
      '16.5h2.6v15h-2.6z"/></svg>';
  static const _snow =
      '<svg viewBox="0 0 48 48" fill="none" stroke="#000" stroke-width="2" '
      'stroke-linecap="round"><path d="M24 14.5v19M15.8 19.25l16.4 9.5M32.2 '
      '19.25l-16.4 9.5M21.3 16.2l2.7 2.5 2.7-2.5M21.3 31.8l2.7-2.5 2.7 2.5M16 '
      '23.3l3.4-1.6-.6-3.6M32 23.3l-3.4-1.6.6-3.6M16 24.7l3.4 1.6-.6 3.6M32 '
      '24.7l-3.4 1.6.6 3.6"/></svg>';

  @override
  Widget build(BuildContext context) {
    final mut = SheetInk.of(context).mut;
    return SizedBox.square(
      dimension: 48,
      child: CustomPaint(
        painter: _MarkPainter(shape, mut),
        child: SvgPicture.string(
          frozen ? _snow : _skip,
          width: 48,
          height: 48,
          colorFilter: ColorFilter.mode(mut, BlendMode.srcIn),
        ),
      ),
    );
  }
}

// The paper disc: 35 across, in the middle of the 48 grid.
const _c = Offset(24, 24);
const _r = 17.5;
const _ink = Color(0xFF14304A);

class _PencilPainter extends CustomPainter {
  final int shape;
  final double press;
  final double? ink;
  final bool saving;
  final double spin;
  final bool dark;
  final Color line, wash;
  const _PencilPainter({
    required this.shape,
    required this.press,
    required this.ink,
    required this.saving,
    required this.spin,
    required this.dark,
    required this.line,
    required this.wash,
  });

  static const _tickIn = Cubic(.33, 1, .68, 1);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final up = 1 - press;
    final disc = Rect.fromCircle(center: _c, radius: _r);

    // Drop shadow, to do only; a hairline stays once pressed.
    _blurCircle(
      canvas,
      _c.translate(0, 1.5),
      _r + 1,
      3,
      (dark ? Colors.black : _ink).withValues(alpha: (dark ? .5 : .28) * up),
    );
    _blurCircle(canvas, _c, _r, 1, _ink.withValues(alpha: .12 * press));

    // The disc, white to warm paper.
    canvas.drawOval(
      disc,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF48485C), Color(0xFF3F3F52)]
              : const [Color(0xFFFFFFFF), Color(0xFFFFFAEE)],
        ).createShader(disc),
    );
    // Raised: a highlight at the top and a soft shade at the bottom.
    // Pressed: a shade at the top.
    _inset(
      canvas,
      const Offset(0, 3),
      1.5,
      -1,
      Colors.white.withValues(alpha: (dark ? .12 : 1) * up),
    );
    _inset(
      canvas,
      const Offset(0, -3),
      4,
      -1,
      (dark ? Colors.black : _ink).withValues(alpha: (dark ? .14 : .05) * up),
    );
    _inset(
      canvas,
      const Offset(0, 2),
      2.5,
      0,
      (dark ? Colors.black : _ink).withValues(
        alpha: (dark ? .24 : .09) * press,
      ),
    );

    // Done: the wash grows in, then its edge, with the shade over it.
    final ms = (ink ?? 0) * 550;
    double part(double from, double length) =>
        ((ms - from) / length).clamp(0.0, 1.0);
    if (ink != null) {
      final fill = Curves.ease.transform(part(120, 300));
      final grow = .3 + .7 * GlassMotion.curve.transform(part(120, 380));
      canvas
        ..save()
        ..translate(24, 24)
        ..scale(grow)
        ..translate(-24, -24)
        ..drawPath(
          _path(_bl, cubic: true),
          Paint()..color = wash.withValues(alpha: wash.a * fill),
        )
        ..restore();
      canvas.drawPath(
        _path(_bl, cubic: true),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = (dark ? const Color(0xFF3B77A6) : const Color(0xFF8FCBEC))
              .withValues(alpha: Curves.ease.transform(part(300, 250))),
      );
      _inset(
        canvas,
        const Offset(0, 2.5),
        3,
        0,
        (dark ? Colors.black : _ink).withValues(
          alpha: (dark ? .45 : .28) * fill,
        ),
      );
    }

    // The pencil: a firm line and a loose one.
    final fade = saving ? .3 : 1.0;
    final (a, b) = _shapes[shape % 3];
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        _path(a),
        pen
          ..strokeWidth = 2.3
          ..color = line.withValues(alpha: fade),
      )
      ..drawPath(
        _path(b),
        pen
          ..strokeWidth = 1.1
          ..color = line.withValues(alpha: .55 * fade),
      );

    if (saving) {
      canvas.drawArc(
        disc,
        spin * 2 * math.pi,
        28 / _r,
        false,
        pen
          ..strokeWidth = 2.3
          ..color = line,
      );
    }

    // The tick draws in, crossing the circle at the top right.
    if (ink != null) {
      final draw = _tickIn.transform(part(0, 300));
      if (draw > 0) {
        final tick = Path()
          ..moveTo(4, 13.5)
          ..cubicTo(6, 14.7, 7.5, 16.5, 8.6, 18.8)
          ..cubicTo(11, 12.5, 14.5, 8, 20.5, 4.5);
        final m = tick.computeMetrics().first;
        canvas
          ..save()
          ..translate(10.5, 3.5)
          ..scale(1.375)
          ..drawPath(
            m.extractPath(0, m.length * draw),
            pen
              ..strokeWidth = 3.1
              ..color = line,
          )
          ..restore();
      }
    }
  }

  /// A CSS outer shadow of the disc: a blurred circle.
  static void _blurCircle(
    Canvas canvas,
    Offset center,
    double radius,
    double blur,
    Color color,
  ) {
    if (color.a == 0) return;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2),
    );
  }

  /// A CSS inset shadow on the disc, which BoxShadow can't draw: everything
  /// outside the moved circle, blurred and clipped to the disc.
  static void _inset(
    Canvas canvas,
    Offset offset,
    double blur,
    double spread,
    Color color,
  ) {
    if (color.a == 0) return;
    canvas
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: _c, radius: _r)))
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Rect.fromCircle(center: _c, radius: _r + 12))
          ..addOval(Rect.fromCircle(center: _c + offset, radius: _r - spread)),
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PencilPainter old) =>
      old.shape != shape ||
      old.press != press ||
      old.ink != ink ||
      old.saving != saving ||
      old.spin != spin ||
      old.dark != dark ||
      old.line != line ||
      old.wash != wash;
}

class _MarkPainter extends CustomPainter {
  final int shape;
  final Color color;
  const _MarkPainter(this.shape, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 48)
      ..drawPath(
        _path(_shapes[shape % 3].$1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.5
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.shape != shape || old.color != color;
}

/// A path from the mockup's numbers: a move, then quadratic curves (the
/// pencil) or cubic ones, closed (the wash).
Path _path(List<double> p, {bool cubic = false}) {
  final path = Path()..moveTo(p[0], p[1]);
  if (cubic) {
    for (var i = 2; i + 5 < p.length; i += 6) {
      path.cubicTo(p[i], p[i + 1], p[i + 2], p[i + 3], p[i + 4], p[i + 5]);
    }
    return path..close();
  }
  for (var i = 2; i + 3 < p.length; i += 4) {
    path.quadraticBezierTo(p[i], p[i + 1], p[i + 2], p[i + 3]);
  }
  return path;
}

// The mockup's pencil circles L0a to L2b and wash BL, on the 48 grid.
const _shapes = [(_l0a, _l0b), (_l1a, _l1b), (_l2a, _l2b)];
const _l0a = <double>[
  18.5,
  7.8,
  22.8,
  7.2,
  24.9,
  7.4,
  27,
  7.7,
  28.9,
  8.5,
  30.9,
  9.3,
  32.6,
  10.4,
  34.3,
  11.5,
  35.8,
  13,
  37.3,
  14.4,
  38.5,
  16.2,
  39.7,
  17.9,
  40.5,
  20,
  41.2,
  22,
  41.4,
  24.3,
  41.6,
  26.5,
  41.1,
  28.7,
  40.6,
  30.9,
  39.4,
  32.9,
  38.3,
  34.9,
  36.6,
  36.4,
  34.9,
  37.9,
  32.9,
  38.9,
  30.9,
  39.9,
  28.8,
  40.5,
  26.6,
  41,
  24.5,
  41,
  22.3,
  41.1,
  20.1,
  40.6,
  18,
  40.2,
  16,
  39.2,
  14,
  38.3,
  12.3,
  36.8,
  10.6,
  35.4,
  9.3,
  33.6,
  8,
  31.7,
  7.3,
  29.6,
  6.5,
  27.4,
  6.3,
  25.2,
  6.1,
  22.9,
  6.4,
  20.6,
  6.8,
  18.4,
  7.7,
  16.2,
  8.5,
  14.1,
  10,
  12.2,
  11.4,
  10.3,
  13.3,
  8.9,
  15.2,
  7.5,
  17.5,
  6.7,
  19.7,
  5.9,
  22,
  5.8,
];
const _l0b = <double>[
  30.3,
  7.9,
  34.3,
  9.5,
  36,
  10.9,
  37.7,
  12.3,
  38.9,
  14.1,
  40.1,
  15.9,
  40.7,
  18.1,
  41.4,
  20.2,
  41.5,
  22.3,
  41.5,
  24.5,
  41.1,
  26.6,
  40.7,
  28.7,
  39.9,
  30.6,
  39.1,
  32.6,
  37.8,
  34.3,
  36.5,
  36,
  34.9,
  37.4,
  33.3,
  38.7,
  31.3,
  39.7,
  29.4,
  40.6,
  27.3,
  40.9,
  25.2,
  41.3,
  23.1,
  41.2,
  21,
  41.1,
  18.9,
  40.5,
  16.9,
  40,
  14.9,
  39,
  13,
  38,
  11.3,
  36.6,
  9.5,
  35.2,
  8.2,
  33.4,
  6.8,
  31.5,
  6,
  29.4,
  5.2,
  27.2,
  5.1,
  24.9,
  4.9,
  22.5,
  5.6,
  20.3,
  6.2,
  18,
  7.4,
  16.1,
  8.6,
  14.2,
  10.2,
  12.6,
  11.8,
  11.1,
  13.7,
  10,
  15.5,
  8.8,
  17.5,
  8,
  19.4,
  7.2,
  21.5,
  6.7,
  23.6,
  6.2,
  25.9,
  6.1,
  28.1,
  6,
  30.4,
  6.5,
];
const _l1a = <double>[
  12.9,
  11.6,
  16.6,
  9.6,
  18.6,
  9,
  20.6,
  8.5,
  22.6,
  8.2,
  24.7,
  8,
  26.7,
  8.2,
  28.8,
  8.4,
  30.9,
  9,
  32.9,
  9.6,
  34.8,
  10.8,
  36.7,
  12,
  38.2,
  13.7,
  39.7,
  15.4,
  40.5,
  17.6,
  41.4,
  19.7,
  41.6,
  22,
  41.7,
  24.2,
  41.3,
  26.5,
  40.8,
  28.7,
  39.9,
  30.7,
  38.9,
  32.7,
  37.5,
  34.4,
  36.2,
  36.1,
  34.4,
  37.5,
  32.7,
  38.9,
  30.7,
  39.8,
  28.7,
  40.7,
  26.5,
  41,
  24.3,
  41.4,
  22,
  41.1,
  19.8,
  40.9,
  17.7,
  40.1,
  15.7,
  39.3,
  13.8,
  38,
  12,
  36.8,
  10.4,
  35.1,
  8.9,
  33.4,
  7.7,
  31.4,
  6.6,
  29.4,
  6,
  27.1,
  5.4,
  24.8,
  5.5,
  22.4,
  5.6,
  20,
  6.4,
  17.8,
  7.3,
  15.5,
  8.8,
  13.6,
  10.3,
  11.8,
  12.2,
  10.4,
  14.1,
  9.1,
  16.2,
  8.3,
];
const _l1b = <double>[
  37.3,
  14.9,
  39.5,
  18.3,
  40.3,
  20.2,
  41.1,
  22.1,
  41.3,
  24.3,
  41.5,
  26.4,
  41.1,
  28.6,
  40.7,
  30.7,
  39.7,
  32.7,
  38.6,
  34.6,
  37,
  36.1,
  35.4,
  37.6,
  33.5,
  38.6,
  31.6,
  39.7,
  29.6,
  40.2,
  27.5,
  40.7,
  25.4,
  40.8,
  23.3,
  40.9,
  21.3,
  40.6,
  19.2,
  40.3,
  17.3,
  39.6,
  15.3,
  38.8,
  13.6,
  37.6,
  11.8,
  36.4,
  10.4,
  34.8,
  9,
  33.2,
  8.1,
  31.2,
  7.1,
  29.3,
  6.7,
  27.2,
  6.2,
  25,
  6.3,
  22.9,
  6.4,
  20.7,
  6.9,
  18.5,
  7.5,
  16.4,
  8.6,
  14.4,
  9.6,
  12.4,
  11.2,
  10.8,
  12.7,
  9.1,
  14.7,
  8,
  16.7,
  6.8,
  18.9,
  6.2,
  21.1,
  5.7,
  23.4,
  5.8,
  25.6,
  5.9,
  27.7,
  6.5,
  29.8,
  7.2,
  31.7,
  8.3,
  33.6,
  9.3,
  35.2,
  10.7,
  36.9,
  12.1,
  38.3,
  13.8,
];
const _l2a = <double>[
  25.2,
  6.9,
  29.5,
  7.6,
  31.5,
  8.5,
  33.5,
  9.4,
  35.1,
  10.9,
  36.8,
  12.3,
  38,
  14.1,
  39.2,
  15.9,
  39.9,
  18,
  40.7,
  20,
  40.9,
  22.2,
  41.2,
  24.3,
  40.9,
  26.5,
  40.6,
  28.6,
  39.7,
  30.6,
  38.9,
  32.6,
  37.5,
  34.3,
  36.2,
  36,
  34.5,
  37.3,
  32.7,
  38.6,
  30.8,
  39.5,
  28.8,
  40.3,
  26.7,
  40.7,
  24.6,
  41.1,
  22.4,
  41.1,
  20.2,
  41,
  18,
  40.5,
  15.8,
  39.9,
  13.8,
  38.8,
  11.8,
  37.7,
  10.2,
  36,
  8.6,
  34.3,
  7.6,
  32.2,
  6.5,
  30.1,
  6.2,
  27.8,
  5.9,
  25.5,
  6.2,
  23.3,
  6.4,
  21,
  7.3,
  18.9,
  8.1,
  16.8,
  9.3,
  15,
  10.5,
  13.2,
  12,
  11.6,
  13.5,
  10,
  15.4,
  8.7,
  17.2,
  7.5,
  19.4,
  6.7,
  21.5,
  5.9,
  23.9,
  5.7,
  26.2,
  5.4,
  28.5,
  5.9,
];
const _l2b = <double>[
  8.8,
  14.8,
  11.5,
  11.4,
  13.4,
  10.3,
  15.2,
  9.1,
  17.2,
  8.6,
  19.3,
  8,
  21.3,
  7.9,
  23.4,
  7.9,
  25.3,
  8.2,
  27.3,
  8.5,
  29.2,
  9.1,
  31,
  9.6,
  32.9,
  10.5,
  34.7,
  11.4,
  36.4,
  12.6,
  38.1,
  13.9,
  39.5,
  15.7,
  40.8,
  17.4,
  41.6,
  19.6,
  42.3,
  21.7,
  42.4,
  24,
  42.4,
  26.2,
  41.7,
  28.4,
  41,
  30.6,
  39.8,
  32.4,
  38.5,
  34.3,
  36.9,
  35.8,
  35.3,
  37.3,
  33.5,
  38.4,
  31.6,
  39.5,
  29.6,
  40.2,
  27.6,
  40.9,
  25.5,
  41.2,
  23.4,
  41.4,
  21.2,
  41.2,
  19.1,
  40.9,
  17.1,
  40.1,
  15.1,
  39.3,
  13.3,
  37.9,
  11.5,
  36.6,
  10.1,
  34.9,
  8.7,
  33.3,
  7.7,
  31.3,
  6.7,
  29.3,
  6.1,
  27.1,
  5.6,
  24.9,
  5.5,
  22.6,
  5.5,
  20.3,
  6,
  18,
  6.6,
  15.7,
  7.9,
  13.7,
];
const _bl = <double>[
  24,
  6.5,
  32,
  5.5,
  41,
  12,
  41.5,
  22,
  42.3,
  32,
  35,
  41.5,
  25,
  41.8,
  14,
  42.2,
  6.3,
  34.5,
  6.6,
  24.5,
  6.8,
  14,
  14.5,
  7.3,
  24,
  6.5,
];
