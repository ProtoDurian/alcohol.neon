import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:puppet/puppet.dart';

import '../../widgets/wisp.dart';

/// Email sign-in Wisp, look "The hill": he lies on a hill that is always
/// there below the form. He never travels. While the box is in use the
/// keyboard slides up in front of the hill; he looks up, smiles, and says
/// "Email" or "Code" in a bubble beside his cheek. An error shows in the
/// same bubble. Signed in, he sits up and cheers.
///
/// Back to front: hill, Wisp, bubble. All of it is hidden from screen
/// readers and lets taps through. The maths follows the approved mockup
/// (Email Wisp motion, option 1).
class WispHill extends StatefulWidget {
  /// The hill's crest under him, from the top of the screen. A change
  /// glides there; it never jumps.
  final double crest;

  /// His width (the crawling stage's), the same all through a step.
  final double width;

  /// The box is in use or an error shows: he looks up and smiles.
  final bool awake;

  /// The word is an error: smaller words, and he doesn't smile.
  final bool error;

  /// The bubble's words, or null for no bubble.
  final String? word;

  /// Signed in: he sits up and cheers.
  final bool cheer;

  /// No room for him, or large text: the hill only.
  final bool hidden;

  const WispHill({
    super.key,
    required this.crest,
    required this.width,
    required this.awake,
    required this.error,
    required this.word,
    required this.cheer,
    required this.hidden,
  });

  /// Small phones, such as iPhone SE, get the smaller form sizes.
  static bool small(Size screen) => screen.height < 700;

  /// His width on a step, as a share of the screen's: size S2.
  static double widthFor(double screenWidth, {required bool code}) =>
      screenWidth * (code ? .411 : .4756);

  /// From his feet up to the top of his head, and to his mouth, per point
  /// of [width].
  static const headRise = 298 / 860, mouthRise = 150 / 860;

  /// His feet sink this far below the crest.
  static const sink = 4.0;

  @override
  State<WispHill> createState() => _WispHillState();
}

double _cl(double x) => x.clamp(0.0, 1.0);
double _ease(double x) => (x = _cl(x)) * x * (3 - 2 * x);
double _out(double x) => 1 - math.pow(1 - _cl(x), 3).toDouble();
double _osc(double t, double hz, [double ph = 0]) =>
    math.sin(2 * math.pi * (hz * t + ph));

/// A blink every 3.7 s, as in the mockup.
double _blink(double t) {
  final u = t % 3.7;
  return u > 3.3 ? math.sin((u - 3.3) / .4 * math.pi) : 0;
}

/// A wing flap [at] seconds in, 0.7 s long.
double _flap(double t, double at) {
  final u = (t - at) / .7;
  return u > 0 && u < 1 ? 48 * math.sin(u * math.pi) : 0;
}

/// The crawling stage: 860 x 540, feet at 448, offset by the puppet's own
/// stage corner (-50, -60).
const _stageW = 860.0, _stageH = 540.0, _feet = 448.0;
const _stageX = -50.0, _stageY = -60.0;

/// His head, in his own units, where the bubble starts.
const _head = Offset(676, 190);

/// The bubble pops [_sayDelay] after he wakes, growing over [_sayMs]; it
/// fades over [_unsayMs]. He looks up over [_wakeMs] and settles back over
/// [_restMs].
const _sayDelay = 260, _sayMs = 200, _unsayMs = 140;
const _wakeMs = 420, _restMs = 600;

class _WispHillState extends State<WispHill>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  Duration _now = Duration.zero, _last = Duration.zero;

  Puppet? _crawlP, _sitP;

  // How awake he is, 0 to 1: from [_careFrom] at [_careT0].
  double _careFrom = 0;
  Duration _careT0 = Duration.zero;

  /// When he last woke: blinks and flaps count from it.
  Duration _wokeAt = Duration.zero;

  // The bubble: its words, when it pops, and when it began to fade.
  String? _word;
  bool _wordError = false;
  Duration? _popAt, _fadeAt;

  // Signed in: when the cheer began.
  Duration? _cheerAt;

  // The crest now, gliding to widget.crest.
  double? _crest;

  bool _still = false;

  @override
  void initState() {
    super.initState();
    _careFrom = widget.awake ? 1 : 0;
    _word = widget.word;
    _wordError = widget.error;
    _popAt = Duration.zero;
    _load();
    _ticker.start();
  }

  Future<void> _load() async {
    final (crawl, sit) = await (
      Wisp.preload(WispPose.crawling),
      Wisp.preload(WispPose.sitting),
    ).wait;
    if (!mounted) return;
    _crawlP = Puppet(crawl)
      ..hidden = const {
        'tuft0',
        'tuft1',
        'tuft2',
        'tuft3',
        'tuft4',
        'tuft5',
        'shadow',
      };
    _sitP = Puppet(sit);
    _frame.value++;
  }

  /// How awake he is now, 0 to 1.
  double get _care {
    final to = widget.awake ? 1.0 : 0.0;
    if (_still) return to;
    final ms = (_now - _careT0).inMilliseconds;
    final f = _ease(ms / (widget.awake ? _wakeMs : _restMs));
    return _careFrom + (to - _careFrom) * f;
  }

  @override
  void didUpdateWidget(WispHill old) {
    super.didUpdateWidget(old);
    final now = _now;
    if (old.awake != widget.awake) {
      // From wherever he is, so a quick tap and blur never snaps.
      final from = old.awake ? 1.0 : 0.0;
      final ms = (now - _careT0).inMilliseconds;
      final f = _ease(ms / (old.awake ? _wakeMs : _restMs));
      _careFrom = _careFrom + (from - _careFrom) * f;
      _careT0 = now;
      if (widget.awake) _wokeAt = now;
    }
    if (old.cheer != widget.cheer) _cheerAt = widget.cheer ? now : null;
    if (old.word != widget.word || old.error != widget.error) {
      final w = widget.word;
      if (w == null) {
        _fadeAt = _still ? null : now;
        if (_still) _word = null;
      } else {
        final showing = _word != null && _fadeAt == null;
        _word = w;
        _wordError = widget.error;
        _fadeAt = null;
        // A new bubble waits for him to look up; new words in a bubble
        // already there pop at once.
        _popAt = _still || showing
            ? now
            : now + const Duration(milliseconds: _sayDelay);
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = _now = now;
    // The crest glides to where it should be (quickly, with no bounce), so
    // a keyboard taller than planned lifts the hill without a jump.
    final to = widget.crest, c = _crest;
    _crest = c == null || _still
        ? to
        : c + (to - c) * (1 - math.exp(-dt.clamp(0, .1) / .06));
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.infinite,
          painter: _HillPainter(this, dark, _frame),
        ),
      ),
    );
  }
}

/// The hill's colours, from the mockup.
class _HillInk {
  final Color a, b, far, rim, blade, blade2, flower, eye;
  const _HillInk(
    this.a,
    this.b,
    this.far,
    this.rim,
    this.blade,
    this.blade2,
    this.flower,
    this.eye,
  );
  static const light = _HillInk(
    Color(0xFFBFDCAE),
    Color(0xFFA5CFC0),
    Color(0xFFCFE5D3),
    Color(0xFFE2F0C9),
    Color(0xFF7FAE78),
    Color(0xFF93BF92),
    Color(0xFFF0A68D),
    Color(0xFFFFF3CF),
  );
  static const dark = _HillInk(
    Color(0xFF3C5F58),
    Color(0xFF203A40),
    Color(0xFF2A464C),
    Color(0xFF6F9C86),
    Color(0xFF6B9A80),
    Color(0xFF4B7568),
    Color(0xFFD99A86),
    Color(0xFFFFE2B0),
  );
}

/// The hill, in the mockup's 402-wide units, its crest (y 0) at x 160.
/// Drawn down to [depth].
ui.Picture _drawHill(bool dark, double depth) {
  final c = dark ? _HillInk.dark : _HillInk.light;
  final r = ui.PictureRecorder(), canvas = Canvas(r);
  double cy(double x) => x < 160
      ? 46 * math.pow((160 - x) / 170, 1.9).toDouble()
      : 52 * math.pow((x - 160) / 252, 2).toDouble();
  void blade(double x, double y, double h, Color col) {
    final p = Path()
      ..moveTo(x - 4, y)
      ..relativeQuadraticBezierTo(-1, -h * .5, -5, -h * .7)
      ..relativeQuadraticBezierTo(5, h * .2, 6, h * .7)
      ..close()
      ..moveTo(x - 1, y)
      ..relativeQuadraticBezierTo(-1, -h * .6, 1, -h)
      ..relativeQuadraticBezierTo(3, h * .4, 2, h)
      ..close()
      ..moveTo(x + 2, y)
      ..relativeQuadraticBezierTo(1, -h * .5, 6, -h * .75)
      ..relativeQuadraticBezierTo(-3, h * .3, -3, h * .75)
      ..close();
    canvas.drawPath(p, Paint()..color = col);
  }

  void flower(double x, double y, double h) {
    canvas.drawPath(
      Path()
        ..moveTo(x, y)
        ..relativeQuadraticBezierTo(1, -h / 2, 0, -h),
      Paint()
        ..color = c.blade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(Offset(x, y - h), 3.6, Paint()..color = c.flower);
    canvas.drawCircle(Offset(x, y - h), 1.3, Paint()..color = c.eye);
  }

  const spots = [
    (24.0, 15.0),
    (58.0, 11.0),
    (232.0, 12.0),
    (262.0, 16.0),
    (300.0, 13.0),
    (352.0, 17.0),
    (384.0, 12.0),
  ];
  const low = [
    (70.0, 96.0, 18.0),
    (300.0, 110.0, 20.0),
    (180.0, 150.0, 18.0),
    (48.0, 190.0, 22.0),
    (345.0, 205.0, 22.0),
    (232.0, 250.0, 22.0),
    (110.0, 275.0, 24.0),
  ];
  final bottom = math.max(430.0, depth);
  // The far hill behind, on the right.
  canvas.drawPath(
    Path()
      ..moveTo(180, 40)
      ..cubicTo(250, 2, 320, -20, 412, -22)
      ..lineTo(412, bottom)
      ..lineTo(180, bottom)
      ..close(),
    Paint()..color = c.far,
  );
  for (final (i, (x, h)) in spots.indexed) {
    if (i % 3 == 1) blade(x + 9, cy(x) + 3, h * .8, c.blade2);
  }
  Path top() => Path()
    ..moveTo(-10, 46)
    ..cubicTo(40, 14, 90, 0, 160, 0)
    ..cubicTo(230, 0, 330, 12, 412, 52);
  canvas.drawPath(
    top()
      ..lineTo(412, bottom)
      ..lineTo(-10, bottom)
      ..close(),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 430), [
        c.a,
        c.b,
      ]),
  );
  canvas.drawPath(
    top(),
    Paint()
      ..color = c.rim.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5,
  );
  canvas.drawPath(
    Path()
      ..moveTo(-10, 150)
      ..cubicTo(80, 96, 210, 120, 412, 190)
      ..lineTo(412, bottom)
      ..lineTo(-10, bottom)
      ..close(),
    Paint()..color = c.rim.withValues(alpha: dark ? .1 : .28),
  );
  for (final (i, (x, h)) in spots.indexed) {
    blade(x, cy(x) + 4, h, i.isOdd ? c.blade2 : c.blade);
  }
  for (final (i, (x, y, h)) in low.indexed) {
    blade(x, y, h, c.blade2);
    if (i.isOdd) flower(x + 14, y + 3, h);
  }
  flower(276, cy(276) + 4, 14);
  flower(44, cy(44) + 4, 12);
  return r.endRecording();
}

class _HillPainter extends CustomPainter {
  final _WispHillState s;
  final bool dark;
  _HillPainter(this.s, this.dark, Listenable frame) : super(repaint: frame);

  static ui.Picture? _hill;
  static String? _hillKey;

  @override
  void paint(Canvas canvas, Size size) {
    final w = s.widget, now = s._now, still = s._still;
    final crest = s._crest ?? w.crest;
    final scale = size.width / 402;

    // The hill: the crest at [crest], down past the screen's bottom.
    final depth = (size.height - crest) / scale + 4;
    final key = '$dark ${depth.ceil()}';
    if (key != _hillKey) {
      _hill?.dispose();
      _hill = _drawHill(dark, depth.ceilToDouble());
      _hillKey = key;
    }
    canvas.save();
    canvas.translate(0, crest);
    canvas.scale(scale);
    canvas.drawPicture(_hill!);
    canvas.restore();

    final crawl = s._crawlP, sit = s._sitP;
    if (crawl == null || sit == null || w.hidden) return;

    final k = w.width / _stageW;
    final left = 70 * scale - 85 * k, top = crest + WispHill.sink - _feet * k;
    final idle = now.inMicroseconds / 1e6;
    final since = (now - s._wokeAt).inMicroseconds / 1e6;

    // Lying: resting, or looking up and smiling, blended by how awake he is.
    final care = s._care;
    Pose pose() {
      final rest = crawl.sample('rest', still ? 3 : idle * .8);
      if (care <= 0) return rest;
      final breath = .5 + .5 * _osc(still ? 0 : idle, .24);
      final awake = <String, double>{
        'gait': .53,
        'head': -7 + (still ? 0 : .8 * _osc(idle, .2)),
        'turn': .35,
        'gazeY': -2.6,
        'smile': w.error ? .2 : 1,
        'blink': still ? 0 : _blink(since),
        'wing': still ? 0 : _flap(since, .2) + _flap(since, 1.9),
        'breath': breath,
      };
      return care >= 1 ? awake : crawl.mix(rest, awake, care);
    }

    final cheerAt = s._cheerAt;
    final cheer = w.cheer
        ? (still || cheerAt == null
              ? 1.0
              : _cl((now - cheerAt).inMilliseconds / 300))
        : 0.0;

    if (cheer < 1) {
      crawl.update(pose());
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, .94 * (1 - cheer)),
      );
      canvas.translate(left, top);
      crawl.paint(canvas, Size(_stageW * k, _stageH * k));
      canvas.restore();
    }

    if (cheer > 0) {
      // Signed in: he sits up on the crest where he lay, and cheers.
      final sw = w.width * 1.05;
      final x = left + 300 * k - .44 * sw * .5;
      final y = crest + WispHill.sink - .925 * sw;
      sit.update(
        sit.sample(
          'cheer',
          still ? 1.1 : (now - (cheerAt ?? now)).inMicroseconds / 1e6,
        ),
      );
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, .94 * cheer),
      );
      canvas.translate(x, y);
      sit.paint(canvas, Size(sw, sw));
      canvas.restore();
      return;
    }

    // The bubble, 12 right of his head, kept on screen.
    final word = s._word;
    final pop = s._popAt;
    if (word == null || pop == null || now < pop) return;
    final text = _bubbleText(word, s._wordError);
    final fadeAt = s._fadeAt;
    final shown = (now - pop).inMilliseconds;
    var q = still ? 1.0 : _cl(shown / _sayMs);
    var grow = still ? 1.0 : .86 + .14 * _out(q);
    if (fadeAt != null) {
      final f = (now - fadeAt).inMilliseconds / _unsayMs;
      if (f >= 1) {
        s._word = null;
        s._fadeAt = null;
        return;
      }
      q *= 1 - f;
      grow = 1;
    }
    final head = crawl.bonePoint('head', _head);
    final hx = left + (head.dx - _stageX) * k,
        hy = top + (head.dy - _stageY) * k;
    final bw = text.width + 22, bh = math.max(36.0, text.height + 14);
    final x = math.min(hx + 12, size.width - 12 - bw);
    final y = hy - 20;
    _paintBubble(canvas, text, Offset(x, y), bw, bh, q, grow);
  }

  TextPainter _bubbleText(String text, bool error) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Gaegu',
        fontWeight: FontWeight.w700,
        fontSize: error ? 18 : 20,
        height: 1.1,
        letterSpacing: error ? .1 : .2,
        wordSpacing: -3,
        color: dark ? const Color(0xFFFFF3E2) : const Color(0xFF513523),
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  void _paintBubble(
    Canvas canvas,
    TextPainter text,
    Offset at,
    double bw,
    double bh,
    double opacity,
    double grow,
  ) {
    const ty = 18.0;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    // It grows from its tail.
    canvas.translate(-8, ty);
    canvas.scale(grow);
    canvas.translate(8, -ty);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, bw, bh),
          const Radius.circular(15),
        ),
      )
      ..addPath(
        Path()
          ..moveTo(14, 0)
          ..cubicTo(12, 6, 7, 9, 0, 10)
          ..relativeCubicTo(5, 3, 10, 3, 14, 1)
          ..close(),
        const Offset(-11, ty - 6),
      );
    canvas.drawPath(
      shape.shift(const Offset(0, 4)),
      Paint()
        ..color = dark ? const Color(0x99000000) : const Color(0x3314304A)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, dark ? 3.5 : 3),
    );
    canvas.drawPath(
      shape.shift(const Offset(0, 1.5)),
      Paint()..color = dark ? const Color(0xFF1F1F2D) : const Color(0xFFE3DCCB),
    );
    canvas.drawPath(
      shape,
      Paint()..color = dark ? const Color(0xFF48485C) : const Color(0xFFFFFCF4),
    );
    text.paint(canvas, Offset(11, (bh - text.height) / 2 + .5));
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HillPainter old) => true;
}
