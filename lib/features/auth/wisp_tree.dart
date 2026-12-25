import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:puppet/puppet.dart';

import '../../widgets/wisp.dart';

/// Email sign-in look C3, "His tree", with branch D and size S2: Wisp rests
/// on the floor and looks around; while the box is in use, or an error
/// shows, a short branch slides in from the left edge, just long enough for
/// him, and he jumps up and hangs from it, saying "Email!", "Code!" or the
/// error in a 1-line bubble. When he drops back down, the branch slides
/// away. Signed in, he sits and cheers.
///
/// Back to front: grass, branch, Wisp, bubble. All of it is hidden from
/// screen readers and lets taps through. The maths follows the approved
/// mockups (email login layers C3, email branch options D, Wisp size S2).
class WispTree extends StatefulWidget {
  /// Where the branch's top should be, from the top of the screen. It moves
  /// there in 380 ms.
  final double led;

  /// He hangs from the branch.
  final bool hang;

  /// While hanging: [WispClip.swing] or [WispClip.hangNap].
  final WispClip clip;

  /// An error shows: he swings with his eyes open. He stays where he is:
  /// the longest error fits beside him.
  final bool error;

  /// The bubble's words, or null for no bubble.
  final String? word;

  /// Signed in: he sits and cheers.
  final bool cheer;

  /// His hanging width, from [hangWidth].
  final double hangWidth;

  /// No room for him, or large text: no Wisp and no branch.
  final bool hidden;

  /// The keyboard's height now.
  final double keyboard;

  const WispTree({
    super.key,
    required this.led,
    required this.hang,
    required this.clip,
    required this.error,
    required this.word,
    required this.cheer,
    required this.hangWidth,
    required this.hidden,
    required this.keyboard,
  });

  /// Small phones, such as iPhone SE, get the smaller sizes.
  static bool small(Size screen) => screen.height < 700;

  /// His width hanging with the branch top at [led] and the keyboard's top
  /// at [keyboardTop]: his lowest fur 5 above the keyboard, and room for the
  /// bubble to his right. Look C3's size; S2 hangs him at 60% of it.
  static double hangWidthFor(
    double screenWidth,
    double keyboardTop,
    double led,
  ) =>
      math.min((keyboardTop - 5 - led) / hangHeight, (screenWidth - 148) / .81);

  /// From the branch top to his lowest fur, per point of hanging width.
  static const hangHeight = .501;

  /// Under this width he hides, and the red line shows instead. S2 on the
  /// iPhone SE code step is about 115.
  static const minWidth = 100.0;

  @override
  State<WispTree> createState() => _WispTreeState();
}

/// Where a body is: its centre and width, so crawling and hanging Wisp can
/// swap in mid air at the same place and size.
typedef _Body = ({double x, double y, double w});

_Body _mix(_Body a, _Body b, double f) => (
  x: a.x + (b.x - a.x) * f,
  y: a.y + (b.y - a.y) * f,
  w: a.w + (b.w - a.w) * f,
);

double _cl(double x) => x.clamp(0.0, 1.0);
double _out(double x) => 1 - math.pow(1 - x, 3).toDouble();

/// Each pose's body in its stage: centre x and y, body width, stage width
/// and height.
const _crawlPose = (x: 418.0, y: 310.0, w: 656.0, sw: 860.0, sh: 540.0);
const _hangPose = (x: 415.0, y: 258.0, w: 638.0, sw: 776.0, sh: 484.0);

/// The branch slides in over [_branchInMs], easing out, and he leaves the
/// grass [_branchLead] after it starts: once it has settled. It slides away
/// over [_branchOutMs], easing in, [_branchOutDelay] after he lands.
const _branchInMs = 380, _branchOutMs = 340;
const _branchLead = Duration(milliseconds: 440);
const _branchOutDelay = Duration(milliseconds: _dropMs + 60);

/// The jump: a crouch, then the flight, rising like a thrown ball (fast,
/// then slowing), so his hands reach the branch at the top of the arc. From
/// behind the keyboard he only rises, already at his hanging size.
const _crouchMs = 80, _flyMs = 380, _riseMs = 340;

/// The drop: falling faster and faster, then landing.
const _dropMs = 400;

/// His head's x in the hanging stage, where the bubble starts.
const _headX = 711.0;

class _Jump {
  final bool up;
  final Duration t0;
  final _Body from;
  final Pose? last;

  /// Up only: the keyboard covers him on the grass when he leaves it, so he
  /// rises from behind it instead. Decided as he leaves.
  bool? behindKeyboard;
  _Jump(this.up, this.t0, this.from, this.last);
}

class _WispTreeState extends State<WispTree>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  Duration _now = Duration.zero;

  Puppet? _hangP, _crawlP, _sitP;
  ui.Image? _bark, _wood, _branch;
  String? _branchKey;

  // How much of the branch shows, 0 to 1, sliding to [_branchTo].
  double _branchFrom = 0, _branchTo = 0;
  Duration _branchT0 = Duration.zero;

  // The clip's clock, a pose to blend from, and the last pose drawn.
  Duration _clipT0 = Duration.zero;
  Pose? _from, _last;
  Pose? _grass;
  _Jump? _jump;
  Duration? _slideT0;
  _Body? _slideFrom, _cur;

  // The branch's top, moving to widget.led.
  double? _ledFrom;
  double _ledTo = 0;
  Duration _ledT0 = Duration.zero;

  // The bubble: its words, when it pops in, and when it began to fade.
  String? _word;
  Duration? _popAt, _fadeAt;

  /// The bubble waits for him to catch the branch.
  bool _popOnCatch = false;

  // Signed in: when the cheer began.
  Duration? _cheerAt;

  // Read in build, for the painter.
  bool _still = false;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _ledTo = widget.led;
    _branchFrom = _branchTo = widget.hang && !widget.cheer ? 1 : 0;
    _word = widget.word;
    _popAt = Duration.zero;
    _load();
    _ticker.start();
  }

  Future<void> _load() async {
    final (hang, crawl, sit) = await (
      Wisp.preload(WispPose.hanging),
      Wisp.preload(WispPose.crawling),
      Wisp.preload(WispPose.sitting),
    ).wait;
    if (!mounted) return;
    _hangP = Puppet(hang);
    _crawlP = Puppet(crawl);
    _sitP = Puppet(sit);
    _cutBark(hang);
    _frame.value++;
  }

  /// The branch art: cut from the hanging puppet's own branch, so no new
  /// picture. [_bark] has the leaf sprigs, [_wood] one strip of bark.
  void _cutBark(PuppetData hang) {
    final p = Puppet(hang)
      ..hidden = {
        for (final n in const [
          'branch1',
          'branch2',
          'farLeg',
          'farArm',
          'body',
          'mouth',
          'whiteleft',
          'irisleft',
          'lashleft',
          'whiteright',
          'irisright',
          'lashright',
          'nearLeg',
          'nearArm',
          'wingFar',
          'bug',
          'wingNear',
        ])
          n,
      };
    p.update(p.sample('swing', 0));
    var r = ui.PictureRecorder();
    p.paint(Canvas(r), const Size(1170, 730));
    final bark = r.endRecording().toImageSync(1118, 230);
    r = ui.PictureRecorder();
    final c = Canvas(r);
    c.drawImage(bark, const Offset(0, -89), Paint());
    final clear = Paint()..blendMode = BlendMode.clear;
    c.drawRect(const Rect.fromLTWH(94, 0, 130, 10), clear);
    c.drawRect(const Rect.fromLTWH(916, 0, 94, 12), clear);
    c.drawRect(const Rect.fromLTWH(488, 62, 110, 8), clear);
    _bark = bark;
    _wood = r.endRecording().toImageSync(1118, 70);
  }

  @override
  void didUpdateWidget(WispTree old) {
    super.didUpdateWidget(old);
    final now = _now, still = _still;
    if (old.led != widget.led) {
      _ledFrom = still ? null : _ledNow;
      _ledTo = widget.led;
      _ledT0 = now;
    }
    var jumped = false;
    if (old.cheer != widget.cheer) {
      _jump = null;
      _slideT0 = null;
      _from = null;
      _clipT0 = now;
      _cheerAt = widget.cheer ? now : null;
      _slideBranch(widget.hang && !widget.cheer, now, jump: still);
    } else if (old.hang != widget.hang) {
      final from = _cur ?? _floorBody();
      if (!still && !widget.hidden && !old.hidden) {
        // Up: the branch slides in first, and he jumps just before it
        // stops. Down: it slides away once he lands.
        _jump = _Jump(
          widget.hang,
          widget.hang ? now + _branchLead : now,
          from,
          old.hang ? _last : null,
        );
        jumped = widget.hang;
        _slideBranch(widget.hang, widget.hang ? now : now + _branchOutDelay);
      } else {
        _jump = null;
        _clipT0 = now;
        _slideBranch(widget.hang, now, jump: true);
      }
      _from = null;
      _slideT0 = null;
    } else if (widget.hang && _jump == null) {
      if (old.clip != widget.clip || old.error != widget.error) {
        _from = _last;
        _clipT0 = now;
      }
      if (!still &&
          (old.error != widget.error || old.hangWidth != widget.hangWidth) &&
          _cur != null) {
        _slideFrom = _cur;
        _slideT0 = now;
      }
    }
    if (old.word != widget.word) {
      final w = widget.word;
      if (w == null) {
        _fadeAt = still ? null : now;
        if (still) _word = null;
      } else {
        _word = w;
        _fadeAt = null;
        _popOnCatch = !still && (jumped || (_jump?.up ?? false));
        _popAt = _popOnCatch
            ? null
            : now + (still ? Duration.zero : const Duration(milliseconds: 120));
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
    _now = now;
    _frame.value++;
  }

  /// Slides the branch in or out from [at]; [jump] just shows or hides it.
  void _slideBranch(bool shown, Duration at, {bool jump = false}) {
    _branchFrom = jump ? (shown ? 1 : 0) : _branchNow;
    _branchTo = shown ? 1 : 0;
    _branchT0 = at;
  }

  /// How much of the branch shows, 0 to 1.
  double get _branchNow {
    final from = _branchFrom, to = _branchTo;
    if (from == to) return to;
    final f =
        (_now - _branchT0).inMilliseconds /
        (to > from ? _branchInMs : _branchOutMs);
    if (f <= 0) return from;
    if (f >= 1) {
      _branchFrom = to;
      return to;
    }
    final e = to > from ? _out(f) : f * f * f;
    return from + (to - from) * e;
  }

  double get _ledNow {
    final from = _ledFrom;
    if (from == null) return _ledTo;
    final f = (_now - _ledT0).inMilliseconds / 380;
    if (f >= 1) {
      _ledFrom = null;
      return _ledTo;
    }
    return from + (_ledTo - from) * _out(_cl(f));
  }

  double _foot(Size s) => WispTree.small(s) ? 12 : 34;

  /// Resting on the floor by his tree: 1.14 x the screen width, feet 34
  /// above the bottom (12 on small phones).
  _Body _floorBody() {
    final s = _size, w = s.width * 1.14, k = w / _crawlPose.sw;
    final x = s.width * .01, y = s.height - _foot(s) - .628 * w;
    return (
      x: x + _crawlPose.x * k,
      y: y + _crawlPose.y * k,
      w: _crawlPose.w * k,
    );
  }

  /// Where his stage's left edge is while hanging: he and a 1-line
  /// "Email!" bubble centred, but far enough left that the longest error
  /// still fits beside him, so errors never move him.
  double _hangLeft(double widest) {
    final s = _size, w = widget.hangWidth;
    final x = math.max((s.width - .836 * w - 91) / 2 - .12 * w, 28 - .146 * w);
    return math.min(x, s.width - 12 - widest - (_headX + 14) / 776 * w - 14);
  }

  /// Hanging with his claws 1 above the branch top, the bubble to his right.
  _Body _hangBody(double widest) {
    final w = widget.hangWidth, k = w / _hangPose.sw, x = _hangLeft(widest);
    final y = _ledNow - 1 - 63 / 776 * w;
    return (x: x + _hangPose.x * k, y: y + _hangPose.y * k, w: _hangPose.w * k);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _size = MediaQuery.sizeOf(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.infinite,
          painter: _TreePainter(this, dark, _frame),
        ),
      ),
    );
  }

  /// The short branch: from the left edge to [tip], just past his right
  /// side, at his size ([scale] 1 is look C3's branch). Drawn once per
  /// length and size.
  ui.Image? _branchFor(double tip, double scale, double ratio) {
    final bark = _bark, wood = _wood;
    if (bark == null || wood == null) return null;
    final key = '${tip.round()} ${scale.toStringAsFixed(2)} $ratio';
    if (key == _branchKey) return _branch;
    final r = ui.PictureRecorder(), c = Canvas(r);
    c.scale(ratio);
    final bk = .36 * scale, k = bk / (1170 / 776), w = tip + 13 * scale;
    final mid = 30 + 17 * bk;
    double thick(double x) =>
        1 - .62 * math.pow(_cl((x - w * .5) / (tip - w * .5)), 1.3);
    double cy(double x) =>
        mid + 4 * scale * math.pow(_cl((x - w * .5) / (w * .5)), 2);
    void leaf(List<double> l, double x, double y, double s, [double flip = 1]) {
      c.save();
      c.translate(x, y);
      c.scale(s * k * flip, s * k);
      c.drawImageRect(
        bark,
        Rect.fromLTWH(l[0], l[1], l[2], l[3]),
        Rect.fromLTWH(l[0] - l[4], l[1] - l[5], l[2], l[3]),
        Paint()..filterQuality = FilterQuality.medium,
      );
      c.restore();
    }

    const b = <double>[918, 14, 92, 84, 930, 99],
        d = <double>[488, 149, 112, 76, 525, 149];
    leaf(b, tip - 5 * scale, cy(tip - 5 * scale) - scale, .9);
    leaf(d, w * .5, cy(w * .5) + 4 * scale, 1);
    leaf(d, w * .84, cy(w * .84) + scale, .72, -1);
    final step = 1 / ratio,
        paint = Paint()..filterQuality = FilterQuality.medium;
    double pong(double u) {
      u = ((u % 2236) + 2236) % 2236;
      return u < 1118 ? u : 2235 - u;
    }

    for (var x = 0.0; x < tip; x += step) {
      final h = 70 * k * thick(x) * math.sqrt(_cl((tip - x) / 3 + .05));
      c.drawImageRect(
        wood,
        Rect.fromLTWH(pong(x / k + 150), 0, 1, 70),
        Rect.fromLTWH(x, cy(x) - h / 2, step + .3, h),
        paint,
      );
    }
    _branch?.dispose();
    _branch = r.endRecording().toImageSync(
      ((w + 20 * scale) * ratio).ceil(),
      (88 * ratio).ceil(),
    );
    _branchKey = key;
    return _branch;
  }
}

/// A clip's still frame, for Reduce Motion.
double _stillAt(String clip) => switch (clip) {
  'swing' => 7,
  'nap' => 6,
  'cheer' => 1.1,
  'rest' => 3,
  _ => 0,
};

/// Whether the keyboard covers resting Wisp, up to the top of his head.
bool _behindKeyboard(Size size, _Body floor, WispTree w) {
  if (w.keyboard <= 0) return false;
  final k = floor.w / _crawlPose.w;
  final headTop = floor.y - (_crawlPose.y - 150) * k;
  return size.height - w.keyboard <= headTop;
}

class _TreePainter extends CustomPainter {
  final _WispTreeState s;
  final bool dark;
  _TreePainter(this.s, this.dark, Listenable frame) : super(repaint: frame);

  static const _tufts = {'tuft0', 'tuft1', 'tuft2', 'tuft3', 'tuft4', 'tuft5'};

  @override
  void paint(Canvas canvas, Size size) {
    final w = s.widget, small = WispTree.small(size), now = s._now;
    final still = s._still;
    final dim = dark
        ? (Paint()
            ..colorFilter = const ColorFilter.matrix([
              .86, 0, 0, 0, 0, //
              0, .86, 0, 0, 0, //
              0, 0, .86, 0, 0, //
              0, 0, 0, 1, 0, //
            ]))
        : null;
    final foot = small ? 12.0 : 34.0;

    final hang = s._hangP, crawl = s._crawlP, sit = s._sitP;
    if (hang == null || crawl == null || sit == null) return;

    final led = s._ledNow;
    final bubble = _bubblePainter(w.word ?? s._word, w.error);
    final widest = _bubbleWidth(_bubblePainter(_longest, true)!);

    // Where he is and what he does this frame.
    final floor = s._floorBody();
    final target = w.hang ? s._hangBody(widest) : floor;
    final hangClip = w.clip.key;
    double clipTime() => still
        ? _stillAt(w.hang ? hangClip : 'rest')
        : (now - s._clipT0).inMicroseconds / 1e6 +
              (w.hang && w.error ? 4.8 : 0);

    _Body b;
    Pose? offPose;
    Puppet? offP;
    var mixF = 1.0, rot = 0.0, sx = 1.0, sy = 1.0;
    late Puppet onP;
    late Pose onPose;
    final j = s._jump;
    var flying = false;
    if (j != null && now < j.t0) {
      // The branch is sliding in; he still rests.
      b = j.from;
      onP = crawl;
      onPose = crawl.sample('rest', (now - s._clipT0).inMicroseconds / 1e6);
    } else if (j != null) {
      final t = (now - j.t0).inMicroseconds / 1000;
      if (j.up) {
        flying = true;
        final behind = j.behindKeyboard ??= _behindKeyboard(size, floor, w);
        final double end;
        if (behind) {
          // He rises from behind the keyboard's top at his hanging size,
          // slowing to a stop with his hands on the branch.
          end = _riseMs.toDouble();
          final x = _cl(t / end), f = 1 - (1 - x) * (1 - x);
          final kbTop = size.height - w.keyboard;
          final a = (
            x: target.x - .05 * target.w,
            y: kbTop + 8 + .3056 * target.w,
            w: target.w,
          );
          b = _mix(a, target, f);
          sy = 1 + .05 * (1 - f);
          sx = 1 - .03 * (1 - f);
          onP = hang;
          onPose = hang.sample(hangClip, 0);
        } else {
          // A crouch, then the flight: his size moves to the hanging size
          // early, while he rises fast and then slows, and his hands meet
          // the branch at the top of the arc.
          end = (_crouchMs + _flyMs).toDouble();
          final a = j.from;
          final x = _cl((t - _crouchMs) / _flyMs);
          final c = math.sin(_cl(t / (2 * _crouchMs)) * math.pi);
          final up = 1 - (1 - x) * (1 - x);
          final across = x * x * (3 - 2 * x);
          final grow = 1 - math.pow(1 - x, 3).toDouble();
          b = (
            x: a.x + (target.x - a.x) * across,
            y: a.y + (target.y - a.y) * up,
            w: a.w + (target.w - a.w) * grow,
          );
          final stretch = math.sin(_cl(x / .6) * math.pi);
          sy = 1 - .08 * c + .06 * stretch;
          sx = 1 + .04 * c - .03 * stretch;
          // A little lean while he flies, gone well before he reaches up.
          rot = -6 * math.sin(_cl(x / .7) * math.pi);
          offP = crawl;
          offPose = crawl.sample(
            'rest',
            (now - s._clipT0).inMicroseconds / 1e6,
          );
          onP = hang;
          onPose = hang.sample(hangClip, 0);
          mixF = _cl((x - .12) / .2);
        }
        if (t >= end) {
          s._jump = null;
          s._clipT0 = j.t0 + Duration(milliseconds: end.round());
          if (s._popOnCatch) {
            s._popOnCatch = false;
            s._popAt = now + const Duration(milliseconds: 40);
          }
        }
      } else {
        // He lets go: no lift, falling faster and faster, then a soft
        // landing.
        final f = math.pow(_cl(t / 300), 2).toDouble(),
            g = t > 300 ? math.sin(_cl((t - 300) / 100) * math.pi) : 0.0;
        b = _mix(j.from, target, f);
        sy = 1 - .07 * g;
        sx = 1 + .03 * g;
        rot = 4 * math.sin(_cl(t / 300) * math.pi);
        offP = hang;
        offPose = j.last ?? hang.sample('swing', 0);
        onP = crawl;
        onPose = crawl.sample('rest', 0);
        mixF = _cl((t - 190) / 45);
        if (t >= _dropMs) {
          s._jump = null;
          s._clipT0 = now;
        }
      }
    } else if (w.cheer) {
      b = target;
      onP = sit;
      onPose = sit.sample(
        'cheer',
        still ? 1.1 : (now - (s._cheerAt ?? now)).inMicroseconds / 1e6,
      );
    } else {
      onP = w.hang ? hang : crawl;
      var q = onP.sample(w.hang ? hangClip : 'rest', clipTime());
      final from = s._from;
      final f = (now - s._clipT0).inMilliseconds / 350;
      if (from != null && f < 1 && f >= 0 && !still) {
        q = onP.mix(from, q, f * f * (3 - 2 * f));
      } else {
        s._from = null;
      }
      onPose = q;
      final t0 = s._slideT0, a = s._slideFrom;
      if (t0 != null && a != null) {
        final e = _out(_cl((now - t0).inMilliseconds / 380));
        b = e < 1 ? _mix(a, target, e) : target;
        if (e >= 1) s._slideT0 = null;
      } else {
        b = target;
      }
    }
    s._cur = b;
    if (!w.cheer) s._last = onPose;

    // Grass stays on the ground when he jumps.
    if (!w.cheer) {
      final g = onP == crawl
          ? onPose
          : offP == crawl
          ? offPose
          : null;
      if (g != null) s._grass = g;
      final fw = size.width * 1.14, fh = fw * 540 / 860;
      crawl.hidden = {
        for (final n in const [
          'shadow',
          'hf',
          'ff',
          'body',
          'mouth',
          'whiteleft',
          'irisleft',
          'lashleft',
          'whiteright',
          'irisright',
          'lashright',
          'hn',
          'fn',
          'wingFar',
          'bug',
          'wingNear',
        ])
          n,
      };
      crawl.update(s._grass ?? crawl.sample('rest', 3));
      canvas.save();
      canvas.translate(size.width * .01, size.height - foot - .628 * fw);
      crawl.paint(canvas, Size(fw, fh));
      canvas.restore();
    }

    // The branch, ending just past his right side, sliding in from the
    // left edge and fading in as it comes. Hidden with him.
    final shown = s._branchNow;
    final scale = w.hangWidth / 287;
    final branch = shown > 0 && !w.hidden
        ? s._branchFor(
            s._hangLeft(widest) + w.hangWidth + 4,
            scale,
            ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3,
          )
        : null;
    if (branch != null) {
      final ratio = branch.height / 88;
      canvas.save();
      canvas.translate(-(1 - shown) * branch.width / ratio, led - 30);
      final fade = _cl(shown / .45);
      canvas.saveLayer(
        null,
        (dim ?? Paint())..color = Color.fromRGBO(0, 0, 0, fade),
      );
      canvas.drawImageRect(
        branch,
        Rect.fromLTWH(0, 0, branch.width.toDouble(), branch.height.toDouble()),
        Rect.fromLTWH(0, 0, branch.width / ratio, 88),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
      canvas.restore();
    }
    if (w.hidden && !w.cheer) return;

    void put(Puppet p, Pose pose, _Body body, double opacity, bool air) {
      if (opacity <= 0) return;
      if (p == sit) {
        // Signed in: he sits, 1.08 x the screen width at most.
        final room = size.height - foot - 200;
        final sw = math.min(size.width * 1.08, room / .86);
        final x = size.width / 2 - .44 * sw, y = size.height - foot - .925 * sw;
        p.hidden = const {};
        p.update(pose);
        final fade = still
            ? 1.0
            : _cl((now - (s._cheerAt ?? now)).inMilliseconds / 300);
        canvas.saveLayer(
          null,
          Paint()..color = Color.fromRGBO(0, 0, 0, .94 * fade),
        );
        canvas.translate(x, y);
        p.paint(canvas, Size(sw, sw));
        canvas.restore();
        return;
      }
      final crawling = p == crawl;
      final d = crawling ? _crawlPose : _hangPose;
      final k = body.w / d.w;
      final left = body.x - d.x * k, top = body.y - d.y * k;
      final width = d.sw * k, height = d.sh * k;
      p.hidden = crawling
          ? (air ? {..._tufts, 'shadow'} : _tufts)
          : const {'branch0', 'branch1', 'branch2'};
      p.update(pose);
      canvas.save();
      // In the air nothing of him shows above the branch.
      if (crawling && air) {
        canvas.clipRect(Rect.fromLTRB(-1e4, led + 4, 1e4, 1e4));
      }
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, .94 * opacity),
      );
      final ox = left + d.x * k, oy = top + height * (crawling ? .82 : .13);
      canvas.translate(ox, oy);
      canvas.rotate(rot * math.pi / 180);
      canvas.scale(sx, sy);
      canvas.translate(-ox, -oy);
      canvas.translate(left, top);
      p.paint(canvas, Size(width, height));
      canvas.restore();
      canvas.restore();
    }

    final air = offP != null || flying;
    if (mixF < 1 && offP != null && offPose != null) {
      put(offP, offPose, b, 1 - mixF * mixF, true);
    }
    if (air) {
      b = (x: b.x, y: math.max(b.y, led - 1 + .3056 * b.w), w: b.w);
    }
    put(onP, onPose, b, mixF < 1 ? 1 - (1 - mixF) * (1 - mixF) : 1.0, air);

    // The bubble, 14 right of his cheek, following his head.
    if (onP == hang && bubble != null && !w.cheer) {
      _paintBubble(canvas, size, bubble, b, led, hang, now, still);
    }
  }

  /// The longest thing he says; it fits beside him without moving him.
  static const _longest = 'Check that email?';

  /// A bubble's width for its words: 11 each side.
  static double _bubbleWidth(TextPainter text) => text.width + 22;

  TextPainter? _bubblePainter(String? text, bool error) {
    if (text == null) return null;
    return TextPainter(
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
  }

  void _paintBubble(
    Canvas canvas,
    Size size,
    TextPainter text,
    _Body b,
    double led,
    Puppet hang,
    Duration now,
    bool still,
  ) {
    final pop = s._popAt;
    if (pop == null || now < pop) return;
    final fadeAt = s._fadeAt;
    final shown = (now - pop).inMilliseconds;
    var opacity = still ? 1.0 : _cl(shown / 150);
    var scale = still
        ? 1.0
        : .6 + .4 * const Cubic(.34, 1.45, .64, 1).transform(_cl(shown / 280));
    if (fadeAt != null) {
      final f = (now - fadeAt).inMilliseconds / 160;
      if (f >= 1) {
        s._word = null;
        s._fadeAt = null;
        return;
      }
      opacity *= 1 - f;
      scale = 1;
    }
    final head = hang.bonePoint('head', const Offset(_headX, 262));
    final k = b.w / _hangPose.w;
    final bw = _bubbleWidth(text);
    final bh = text.height + 14;
    final x = math.min(
      b.x + (head.dx + 14 - _hangPose.x) * k + 14,
      size.width - 12 - bw,
    );
    final my = b.y + (head.dy - 4 - _hangPose.y) * k;
    final floor = size.height - s.widget.keyboard;
    final y = math.max(math.min(my - bh / 2, floor - 6 - bh), led + 12);
    final ty = (my - y).clamp(11.0, bh - 17);
    canvas.save();
    canvas.translate(x, y);
    canvas.translate(-8, ty);
    canvas.scale(scale);
    canvas.translate(8, -ty);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, bw, bh),
          Radius.circular(bh * .42),
        ),
      )
      ..addPath(
        Path()
          ..moveTo(14, 0)
          ..cubicTo(12, 6, 7, 9, 0, 10)
          ..relativeCubicTo(5, 3, 10, 3, 14, 1)
          ..close(),
        Offset(-11, ty - 6),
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
  bool shouldRepaint(_TreePainter old) => true;
}
