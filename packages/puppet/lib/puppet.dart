/// Puppet: a tiny 2D character player. It knows nothing about any one
/// character; everything comes from the .puppet file. See ../README.md.
/// Runs the same maths as ../web/puppet.js.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

typedef Pose = Map<String, double>;

class PuppetParam {
  final double min, max, rest;
  final String label;
  const PuppetParam(this.min, this.max, this.rest, this.label);
}

/// Points of a curve, flattened: x0, y0, x1, y1, …
class _Curve {
  final Float64List k;
  _Curve(List<dynamic> points)
    : k = Float64List.fromList([
        for (final p in points)
          for (final v in p as List) (v as num).toDouble(),
      ]);
  int get n => k.length >> 1;

  double line(double x) {
    if (x <= k[0]) return k[1];
    if (x >= k[k.length - 2]) return k[k.length - 1];
    var i = 0;
    while (x >= k[i * 2 + 2]) {
      i++;
    }
    final a = i * 2;
    return k[a + 1] + ((k[a + 3] - k[a + 1]) * (x - k[a])) / (k[a + 2] - k[a]);
  }

  double _slope(int j) => j < 0 || j >= n - 1
      ? 0
      : (k[j * 2 + 3] - k[j * 2 + 1]) / (k[j * 2 + 2] - k[j * 2]);
  double _tangent(int j) {
    final a = _slope(j - 1), b = _slope(j);
    return a * b <= 0 ? 0 : (2 * a * b) / (a + b);
  }

  /// Smooth keyframes that never overshoot a key.
  double ease(double t) {
    if (t <= k[0]) return k[1];
    if (t >= k[k.length - 2]) return k[k.length - 1];
    var i = 0;
    while (t >= k[i * 2 + 2]) {
      i++;
    }
    final a = i * 2,
        h = k[a + 2] - k[a],
        u = (t - k[a]) / h,
        u2 = u * u,
        u3 = u2 * u;
    return (2 * u3 - 3 * u2 + 1) * k[a + 1] +
        (u3 - 2 * u2 + u) * h * _tangent(i) +
        (-2 * u3 + 3 * u2) * k[a + 3] +
        (u3 - u2) * h * _tangent(i + 1);
  }
}

class _Term {
  final double k;
  final List<(int, _Curve?)> of;
  _Term(this.k, this.of);
}

/// A sum of terms; a term is a number times any number of (curved) params.
class _Driver {
  final List<_Term> terms;
  _Driver(this.terms);
  double value(Float64List p) {
    var s = 0.0;
    for (final t in terms) {
      var v = t.k;
      for (final (i, c) in t.of) {
        v *= c == null ? p[i] : c.line(p[i]);
        if (v == 0) break;
      }
      s += v;
    }
    return s;
  }
}

class _Follow {
  final int bone;
  final double x, y;
  final _Driver by;
  _Follow(this.bone, this.x, this.y, this.by);
}

class _Bone {
  final int parent;
  final double x, y;
  final _Driver? rot, sx, sy, tx, ty;
  final List<_Follow> follow;
  _Bone(
    this.parent,
    this.x,
    this.y,
    this.rot,
    this.sx,
    this.sy,
    this.tx,
    this.ty,
    this.follow,
  );
}

class _Morph {
  final _Driver by;
  final Int16List? xy, uv;
  _Morph(this.by, this.xy, this.uv);
}

class _Part {
  final String name;
  final int n, from;
  final Float32List xy, uv;
  final Uint16List tri;
  final List<int> bones;
  final Uint8List? w;
  final _Driver? opacity;
  final List<double> tint;
  final List<_Morph> morphs;
  _Part(
    this.name,
    this.n,
    this.from,
    this.xy,
    this.uv,
    this.tri,
    this.bones,
    this.w,
    this.opacity,
    this.tint,
    this.morphs,
  );
}

class _Track {
  final int param;
  final _Curve? keys, amp;
  final double hz, phase;
  _Track(this.param, this.keys, this.amp, this.hz, this.phase);
}

class PuppetClip {
  final String label;
  final double duration;
  final bool once;
  final List<_Track> _tracks;
  PuppetClip._(this.label, this.duration, this.once, this._tracks);
}

/// A loaded character: its data and its picture. Share one between widgets.
class PuppetData {
  final ui.Image image;
  final Rect stage;
  final Map<String, PuppetParam> params;
  final Map<String, PuppetClip> clips;
  final List<String> _names;
  final List<_Bone> _bones;
  final Map<String, int> _boneAt;
  final List<_Part> _parts;
  final int vertices, triangles;
  PuppetData._(
    this.image,
    this.stage,
    this.params,
    this.clips,
    this._names,
    this._bones,
    this._boneAt,
    this._parts,
    this.vertices,
    this.triangles,
  );

  /// Loads `<path>.puppet.json` and `<path>.webp` from the asset bundle.
  static Future<PuppetData> asset(String path, {AssetBundle? bundle}) async {
    final b = bundle ?? rootBundle;
    final text = await b.loadString('$path.puppet.json', cache: false);
    final bytes = await b.load('$path.webp');
    return parse(
      text,
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  }

  static Future<PuppetData> parse(String json, Uint8List imageBytes) async {
    final codec = await ui.instantiateImageCodec(imageBytes);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return fromJson(jsonDecode(json) as Map<String, dynamic>, image);
  }

  static PuppetData fromJson(Map<String, dynamic> f, ui.Image image) {
    if (f['puppet'] != 1) {
      throw FormatException('Not a puppet v1 file: ${f['puppet']}');
    }
    final params = {
      for (final MapEntry(:key, :value)
          in (f['params'] as Map<String, dynamic>).entries)
        key: PuppetParam(
          _d(value['min']),
          _d(value['max']),
          _d(value['rest']),
          value['label'] as String,
        ),
    };
    final names = params.keys.toList(),
        index = {for (var i = 0; i < names.length; i++) names[i]: i};
    int param(Object? n) =>
        index[n] ?? (throw FormatException('Unknown param $n'));
    _Driver? driver(Object? t) => t == null
        ? null
        : _Driver([
            for (final x in t as List)
              _Term(_d((x as List)[0]), [
                for (final o in x.skip(1))
                  (
                    param((o as List)[0]),
                    o.length > 1 ? _Curve(o[1] as List) : null,
                  ),
              ]),
          ]);
    final boneAt = <String, int>{}, bones = <_Bone>[];
    for (final b in f['bones'] as List) {
      bones.add(
        _Bone(
          b['parent'] == null ? -1 : boneAt[b['parent']]!,
          _d(b['x']),
          _d(b['y']),
          driver(b['rot']),
          driver(b['sx']),
          driver(b['sy']),
          driver(b['tx']),
          driver(b['ty']),
          [
            for (final w in (b['follow'] as List? ?? const []))
              _Follow(
                boneAt[w['bone']]!,
                _d(w['point'][0]),
                _d(w['point'][1]),
                driver(w['by'])!,
              ),
          ],
        ),
      );
      boneAt[b['name'] as String] = bones.length - 1;
    }
    final made = <String, _Part>{}, parts = <_Part>[];
    var v = 0, t = 0;
    for (final p in f['parts'] as List) {
      final _Part q;
      List<int> named(Object? l) => [for (final n in l as List) boneAt[n]!];
      if (p['like'] != null) {
        // The same part again, mirrored left to right about x = mirror.
        final s = made[p['like']]!, c = _d(p['mirror']) * 64;
        Int16List? flip(Int16List? a) => a == null
            ? null
            : Int16List.fromList([
                for (var i = 0; i < a.length; i++) i.isOdd ? a[i] : -a[i],
              ]);
        q = _Part(
          p['name'] as String,
          s.n,
          v,
          Float32List.fromList([
            for (var i = 0; i < s.xy.length; i++)
              i.isOdd ? s.xy[i] : c - s.xy[i],
          ]),
          s.uv,
          s.tri,
          p['bones'] == null ? s.bones : named(p['bones']),
          s.w,
          driver(p['opacity']),
          s.tint,
          [for (final m in s.morphs) _Morph(m.by, flip(m.xy), m.uv)],
        );
      } else {
        q = _Part(
          p['name'] as String,
          p['vertices'] as int,
          v,
          Float32List.fromList([for (final n in _i16(p['xy'])!) n.toDouble()]),
          Float32List.fromList([for (final n in _u16(p['uv'])) n.toDouble()]),
          _u16(p['tri']),
          named(p['bones']),
          p['weights'] == null ? null : base64Decode(p['weights'] as String),
          driver(p['opacity']),
          [
            for (final c in (p['tint'] as List? ?? const [1, 1, 1])) _d(c),
          ],
          [
            for (final m in (p['morphs'] as List? ?? const []))
              _Morph(driver(m['by'])!, _i16(m['xy']), _i16(m['uv'])),
          ],
        );
      }
      made[p['name'] as String] = q;
      parts.add(q);
      v += q.n;
      t += q.tri.length;
    }
    final s = f['stage'] as Map<String, dynamic>;
    return PuppetData._(
      image,
      Rect.fromLTWH(_d(s['x']), _d(s['y']), _d(s['w']), _d(s['h'])),
      params,
      {
        for (final MapEntry(:key, :value)
            in (f['clips'] as Map<String, dynamic>).entries)
          key: PuppetClip._(
            value['label'] as String,
            _d(value['duration']),
            value['once'] == true,
            [
              for (final MapEntry(key: n, value: r)
                  in (value['tracks'] as Map<String, dynamic>).entries)
                _Track(
                  param(n),
                  r['keys'] == null ? null : _Curve(r['keys'] as List),
                  r['osc'] == null ? null : _Curve(r['osc']['amp'] as List),
                  r['osc'] == null ? 0 : _d(r['osc']['hz']),
                  r['osc'] == null ? 0 : _d(r['osc']['phase'] ?? 0),
                ),
            ],
          ),
      },
      names,
      bones,
      boneAt,
      parts,
      v,
      t,
    );
  }

  static double _d(Object? v) => (v as num).toDouble();
  static Int16List? _i16(Object? s) => s == null
      ? null
      : Uint8List.fromList(base64Decode(s as String)).buffer.asInt16List();
  static Uint16List _u16(Object? s) =>
      Uint8List.fromList(base64Decode(s as String)).buffer.asUint16List();
}

/// Works out and paints one character. Reuses its buffers, so keep it around.
class Puppet {
  final PuppetData data;
  late final Float64List _p = Float64List(data._names.length),
      _m = Float64List(data._bones.length * 6);
  late final Float32List positions = Float32List(data.vertices * 2),
      uvs = Float32List(data.vertices * 2);
  late final Int32List colors = Int32List(data.vertices);
  late final Uint16List indices = Uint16List(data.triangles);
  int count = 0;

  /// Parts not drawn, by name, such as Wisp's own butterfly when it flies
  /// on its own layer. Takes effect on the next [update].
  Set<String> hidden = const {};
  late final Paint _paint = Paint()
    ..shader = ui.ImageShader(
      data.image,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );
  Puppet(this.data);

  double _drive(_Driver? d, double none) => d == null ? none : d.value(_p);

  /// The pose of a clip at a time.
  Pose sample(String clip, double seconds) {
    final c =
            data.clips[clip] ??
            (throw ArgumentError.value(clip, 'clip', 'not in this puppet')),
        d = c.duration;
    final t = c.once ? seconds.clamp(0.0, d) : seconds % d;
    return {
      for (final r in c._tracks)
        data._names[r.param]:
            (r.keys?.ease(t) ?? data.params[data._names[r.param]]!.rest) +
            (r.amp == null
                ? 0
                : r.amp!.ease(t) * math.sin(2 * math.pi * r.hz * t + r.phase)),
    };
  }

  /// Blends two poses: 0 is [a], 1 is [b].
  Pose mix(Pose a, Pose b, double f) => {
    for (final n in data._names)
      n: ui.lerpDouble(
        a[n] ?? data.params[n]!.rest,
        b[n] ?? data.params[n]!.rest,
        f,
      )!,
  };

  void update(Pose pose) {
    final p = _p, m = _m;
    for (var i = 0; i < p.length; i++) {
      final n = data._names[i];
      p[i] = pose[n] ?? data.params[n]!.rest;
    }
    for (var i = 0; i < data._bones.length; i++) {
      final b = data._bones[i],
          r = _drive(b.rot, 0) * math.pi / 180,
          sx = _drive(b.sx, 1),
          sy = _drive(b.sy, 1);
      var tx = _drive(b.tx, 0), ty = _drive(b.ty, 0);
      for (final f in b.follow) {
        final w = f.by.value(p), o = f.bone * 6;
        if (w == 0) continue;
        tx += w * (m[o] * f.x + m[o + 2] * f.y + m[o + 4] - f.x);
        ty += w * (m[o + 1] * f.x + m[o + 3] * f.y + m[o + 5] - f.y);
      }
      final c = math.cos(r),
          s = math.sin(r),
          a = c * sx,
          bb = s * sx,
          cc = -s * sy,
          d = c * sy;
      final e = b.x + tx - a * b.x - cc * b.y,
          g = b.y + ty - bb * b.x - d * b.y,
          k = i * 6;
      if (b.parent < 0) {
        m[k] = a;
        m[k + 1] = bb;
        m[k + 2] = cc;
        m[k + 3] = d;
        m[k + 4] = e;
        m[k + 5] = g;
      } else {
        final q = b.parent * 6,
            m0 = m[q],
            m1 = m[q + 1],
            m2 = m[q + 2],
            m3 = m[q + 3];
        m[k] = m0 * a + m2 * bb;
        m[k + 1] = m1 * a + m3 * bb;
        m[k + 2] = m0 * cc + m2 * d;
        m[k + 3] = m1 * cc + m3 * d;
        m[k + 4] = m0 * e + m2 * g + m[q + 4];
        m[k + 5] = m1 * e + m3 * g + m[q + 5];
      }
    }
    count = 0;
    final on = <(double, _Morph)>[];
    for (final q in data._parts) {
      if (hidden.contains(q.name)) continue;
      final o = _drive(q.opacity, 1).clamp(0.0, 1.0);
      if (o < .003) continue;
      on.clear();
      for (final h in q.morphs) {
        final w = h.by.value(p);
        if (w > 1e-4 || w < -1e-4) on.add((w, h));
      }
      int ch(double v) => (v * 255).round();
      final color =
              ch(o) << 24 |
              ch(q.tint[0]) << 16 |
              ch(q.tint[1]) << 8 |
              ch(q.tint[2]),
          nb = q.bones.length,
          ws = q.w;
      for (var i = 0; i < q.n; i++) {
        final a = i * 2;
        var x = q.xy[a].toDouble(),
            y = q.xy[a + 1].toDouble(),
            u = q.uv[a].toDouble(),
            v = q.uv[a + 1].toDouble();
        for (final (w, h) in on) {
          final d = h.xy, e = h.uv;
          if (d != null) {
            x += w * d[a];
            y += w * d[a + 1];
          }
          if (e != null) {
            u += w * e[a];
            v += w * e[a + 1];
          }
        }
        x /= 32;
        y /= 32;
        var px = 0.0, py = 0.0;
        if (nb == 1) {
          final k = q.bones[0] * 6;
          px = m[k] * x + m[k + 2] * y + m[k + 4];
          py = m[k + 1] * x + m[k + 3] * y + m[k + 5];
        } else {
          var s = 0;
          for (var b = 0; b < nb; b++) {
            final w = ws![i * nb + b], k = q.bones[b] * 6;
            if (w == 0) continue;
            px += w * (m[k] * x + m[k + 2] * y + m[k + 4]);
            py += w * (m[k + 1] * x + m[k + 3] * y + m[k + 5]);
            s += w;
          }
          px /= s;
          py /= s;
        }
        final j = (q.from + i) * 2;
        positions[j] = px;
        positions[j + 1] = py;
        uvs[j] = u / 32;
        uvs[j + 1] = v / 32;
        colors[q.from + i] = color;
      }
      for (var i = 0; i < q.tri.length; i++) {
        indices[count + i] = q.tri[i] + q.from;
      }
      count += q.tri.length;
    }
  }

  /// Where [point], in the character's own units, is after the last
  /// [update], moved with [bone]: for example to keep a speech bubble by
  /// the head.
  Offset bonePoint(String bone, Offset point) {
    final i =
        data._boneAt[bone] ??
        (throw ArgumentError.value(bone, 'bone', 'not in this puppet'));
    final m = _m, k = i * 6;
    return Offset(
      m[k] * point.dx + m[k + 2] * point.dy + m[k + 4],
      m[k + 1] * point.dx + m[k + 3] * point.dy + m[k + 5],
    );
  }

  void paint(Canvas canvas, Size size) {
    final s = data.stage,
        k = math.min(size.width / s.width, size.height / s.height);
    canvas.save();
    // Scenery (a branch, grass) can be longer than the stage.
    canvas.translate(
      (size.width - s.width * k) / 2,
      (size.height - s.height * k) / 2,
    );
    canvas.scale(k);
    canvas.translate(-s.left, -s.top);
    canvas.clipRect(s);
    final v = ui.Vertices.raw(
      VertexMode.triangles,
      positions,
      textureCoordinates: uvs,
      colors: colors,
      indices: Uint16List.sublistView(indices, 0, count),
    );
    canvas.drawVertices(v, BlendMode.modulate, _paint);
    v.dispose();
    canvas.restore();
  }
}

/// Shows a character playing [clip]. Changing [clip] blends into the new one.
/// With Reduce Motion on, it holds a still pose.
class PuppetView extends StatefulWidget {
  final PuppetData data;

  /// Null holds still in [pose].
  final String? clip;

  /// Controls to set by hand on top of the clip, for example `{'turn': -1}`.
  final Pose pose;

  /// Called at the end of each loop (or once, for clips that play once).
  final void Function(String clip)? onEnd;
  final String? semanticLabel;

  /// Parts not drawn, by name.
  final Set<String> hide;

  /// A clip played again carries on from where it stopped, and controls the
  /// new clip doesn't drive stay where they were (a branch climbed along
  /// doesn't slide back while the climber swings).
  final bool resume;
  const PuppetView({
    super.key,
    required this.data,
    this.clip,
    this.pose = const {},
    this.onEnd,
    this.semanticLabel,
    this.hide = const {},
    this.resume = false,
  });
  @override
  State<PuppetView> createState() => _PuppetViewState();
}

class _PuppetViewState extends State<PuppetView>
    with SingleTickerProviderStateMixin {
  late Puppet _puppet = Puppet(widget.data)..hidden = widget.hide;
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  Duration _now = Duration.zero, _start = Duration.zero, _blend = Duration.zero;
  Pose _pose = const {};
  Pose? _from;
  int _loops = 0;

  /// With [PuppetView.resume]: where each clip stopped, in seconds, and the
  /// controls held from the clips before.
  final _stopped = <String, double>{};
  Pose _held = const {};

  /// The pose last drawn.
  @visibleForTesting
  Pose get current => _pose;

  /// A play-once clip has reached its end, so rebuilds must not replay it.
  bool _done = false;

  /// Paused by a [TickerMode] above; the clip resumes where it stopped.
  bool _paused = false, _resumed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.valuesOf(context).enabled;
    if (!on) {
      _paused = true;
    } else if (_paused) {
      _paused = false;
      _resumed = true;
    }
    _run();
  }

  @override
  void didUpdateWidget(PuppetView old) {
    super.didUpdateWidget(old);
    final swapped = old.data != widget.data;
    if (swapped) _puppet = Puppet(widget.data);
    _puppet.hidden = widget.hide;
    if (swapped || old.clip != widget.clip) {
      // Another character has other controls, so there is nothing to blend from.
      _from = swapped ? null : _pose;
      var from = 0.0;
      if (widget.resume && !swapped) {
        if (old.clip != null) {
          _stopped[old.clip!] = (_now - _start).inMicroseconds / 1e6;
        }
        _held = _pose;
        from = _stopped[widget.clip] ?? 0;
      } else {
        _stopped.clear();
        _held = const {};
      }
      _start = _now - Duration(microseconds: (from * 1e6).round());
      _blend = _now;
      final c = widget.data.clips[widget.clip];
      _loops = c == null ? 0 : from ~/ c.duration;
      _done = false;
    }
    _run();
  }

  void _run() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.clip != null && !still) {
      if (!_ticker.isActive && !_done) {
        _now = _start = _blend = Duration.zero;
        _ticker.start();
      }
    } else {
      _ticker.stop();
      _pose = widget.pose;
      _puppet.update(_pose);
      _frame.value++;
      _loops = 0;
      _done = false;
    }
  }

  void _tick(Duration now) {
    // A muted ticker keeps counting; skip the time it spent paused.
    if (_resumed) {
      _start += now - _now;
      _resumed = false;
    }
    _now = now;
    final clip = widget.clip!,
        t = (now - _start).inMicroseconds / 1e6,
        c =
            widget.data.clips[clip] ??
            (throw ArgumentError.value(clip, 'clip', 'not in this puppet'));
    var p = _puppet.sample(clip, t);
    if (_held.isNotEmpty) p = {..._held, ...p};
    final f = (now - _blend).inMicroseconds / 1e6 / .35;
    if (_from != null && f < 1) {
      p = _puppet.mix(_from!, p, f * f * (3 - 2 * f));
    } else {
      _from = null;
    }
    _pose = widget.pose.isEmpty ? p : {...p, ...widget.pose};
    _puppet.update(_pose);
    _frame.value++;
    final loops = t ~/ c.duration;
    if (loops > _loops) {
      _loops = loops;
      if (c.once) {
        _done = true;
        _ticker.stop();
      }
      widget.onEnd?.call(clip);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticLabel,
    image: widget.semanticLabel != null,
    child: RepaintBoundary(
      child: AspectRatio(
        aspectRatio: widget.data.stage.width / widget.data.stage.height,
        child: CustomPaint(painter: _PuppetPainter(_puppet, _frame)),
      ),
    ),
  );
}

class _PuppetPainter extends CustomPainter {
  final Puppet puppet;
  _PuppetPainter(this.puppet, Listenable frame) : super(repaint: frame);
  @override
  void paint(Canvas canvas, Size size) => puppet.paint(canvas, size);
  @override
  bool shouldRepaint(_PuppetPainter old) => old.puppet != puppet;
}
