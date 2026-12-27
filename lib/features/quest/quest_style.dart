import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../habit/habit_picture.dart';
import 'wisp_board.dart';

/// The friend quest mockup's colours (Sky paper, Moonlit dark), exactly as
/// approved, so the quest screens match it.
@immutable
class QuestInk {
  final Color bg, glass, ink, muted, pop, link, acc, on, edge, sep, dash;
  final Color flat, track, button2, button2Edge, rim, amber, amberInk;
  final List<BoxShadow> shadow;
  final bool dark;

  const QuestInk._({
    required this.bg,
    required this.glass,
    required this.ink,
    required this.muted,
    required this.pop,
    required this.link,
    required this.acc,
    required this.on,
    required this.edge,
    required this.sep,
    required this.dash,
    required this.flat,
    required this.track,
    required this.button2,
    required this.button2Edge,
    required this.rim,
    required this.amber,
    required this.amberInk,
    required this.shadow,
    required this.dark,
  });

  static const light = QuestInk._(
    bg: Color(0xFFFFF3DE),
    glass: Color(0xFFFFFCF4),
    ink: Color(0xFF513523),
    muted: Color(0xFF6F5747),
    pop: Color(0xFFB3E3FF),
    link: Color(0xFF235B82),
    acc: Color(0xFF416078),
    on: Colors.white,
    edge: Color(0xFF2B3F4F),
    sep: Color(0x2E3C3C43),
    dash: Color(0xFFA8937F),
    flat: Color(0xFFF3E8D4),
    track: Color(0x4D416078),
    button2: Color(0xFFFFFCF4),
    button2Edge: Color(0xFFE3DCCB),
    rim: Colors.white,
    amber: Color(0xFFFFE4B1),
    amberInk: Color(0xFF944C23),
    shadow: [
      BoxShadow(color: Color(0x1414304A), offset: Offset(0, 1), blurRadius: 3),
      BoxShadow(
        color: Color(0x4D14304A),
        offset: Offset(0, 5),
        blurRadius: 16,
        spreadRadius: -8,
      ),
    ],
    dark: false,
  );

  static const moonlit = QuestInk._(
    bg: Color(0xFF262638),
    glass: Color(0xFF363647),
    ink: Color(0xFFFFF3E2),
    muted: Color(0xFFDDD3C8),
    pop: Color(0xFF215078),
    link: Color(0xFFB3E3FF),
    acc: Color(0xFF85CAFF),
    on: Color(0xFF132F45),
    edge: Color(0xFF5885A8),
    sep: Color(0x29FFFFFF),
    dash: Color(0xFF8D8898),
    flat: Color(0xFF2D2D3E),
    track: Color(0x4D85CAFF),
    button2: Color(0xFF48485C),
    button2Edge: Color(0xFF1F1F2D),
    rim: Color(0x26FFFFFF),
    amber: Color(0xFF5D3A29),
    amberInk: Color(0xFFFFC078),
    shadow: [
      BoxShadow(color: Color(0x45000000), offset: Offset(0, 1), blurRadius: 3),
      BoxShadow(
        color: Color(0x99000000),
        offset: Offset(0, 6),
        blurRadius: 16,
        spreadRadius: -8,
      ),
    ],
    dark: true,
  );

  static QuestInk of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? moonlit : light;
}

/// Text styles from the mockup.
class QuestText {
  static TextStyle title(QuestInk k) => TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 44 / 30,
    color: k.ink,
  );
  static TextStyle section(QuestInk k) =>
      TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: k.muted);
  static TextStyle name(QuestInk k) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.2,
    color: k.ink,
  );
  static TextStyle heading(QuestInk k) => TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.3,
    letterSpacing: -0.2,
    color: k.ink,
  );
  static TextStyle body(QuestInk k) =>
      TextStyle(fontSize: 15, height: 1.4, color: k.muted);
  static TextStyle hand(QuestInk k, double size) => TextStyle(
    fontFamily: 'Gaegu',
    fontWeight: FontWeight.w700,
    fontSize: size,
    height: 1.08,
    wordSpacing: -size * 0.08,
    color: k.ink,
  );
}

/// Gaegu text with the mockup's tucked-in apostrophe.
class HandText extends StatelessWidget {
  final String text;
  final double size;
  final Color? color;
  final TextAlign? align;
  const HandText(
    this.text, {
    super.key,
    this.size = 24,
    this.color,
    this.align,
  });

  @override
  Widget build(BuildContext context) {
    var style = QuestText.hand(QuestInk.of(context), size);
    if (color != null) style = style.copyWith(color: color);
    return Text.rich(
      chalkSpans(text, style),
      style: style,
      textAlign: align,
      semanticsLabel: text,
    );
  }
}

/// A card on the paper: the mockup's `.card`.
class QuestCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const QuestCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  /// A list card: rows with separators.
  const QuestCard.list({super.key, required this.child, this.onTap})
    : padding = const EdgeInsets.fromLTRB(14, 4, 6, 4);

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: k.glass,
        borderRadius: BorderRadius.circular(22),
        boxShadow: k.shadow,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: box,
    );
  }
}

/// Rows in a [QuestCard.list], with hairlines between them.
class QuestRows extends StatelessWidget {
  final List<Widget> children;
  const QuestRows({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: k.sep),
          children[i],
        ],
      ],
    );
  }
}

/// A section label above a card: "Quests", "Friends".
class QuestSection extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const QuestSection(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 7),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: QuestText.section(k)),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

enum FaceState { open, done, resting }

/// A friend's ring: their first letter in a circle. Blue when done today;
/// dashed while resting. Never says who missed: open and missed look alike.
class FaceRing extends StatelessWidget {
  final String letter;
  final FaceState state;
  final double size;

  /// Read by screen readers, such as "Jo, not yet". Null hides it, for when
  /// the row says it already.
  final String? label;

  const FaceRing(
    this.letter, {
    super.key,
    this.state = FaceState.open,
    this.size = 26,
    this.label,
  });

  /// The letter for a username: its first letter or digit, upper case.
  static String letterOf(String name) {
    final m = RegExp(r'[\p{L}\p{N}]', unicode: true).firstMatch(name);
    return (m?.group(0) ?? '?').toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final big = size >= 44;
    final ring = big ? 3.5 : 2.5;
    final done = state == FaceState.done;
    final resting = state == FaceState.resting;
    final face = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          fill: done ? k.pop : (resting ? Colors.transparent : k.glass),
          ring: done ? k.acc : (resting ? k.dash : k.track),
          width: resting ? 1.5 : ring,
          dashed: resting,
        ),
        child: Center(
          child: Text(
            letter,
            style: TextStyle(
              fontSize: size * 0.42,
              fontWeight: FontWeight.w700,
              height: 1,
              color: resting ? k.muted : k.ink,
            ),
          ),
        ),
      ),
    );
    if (label == null) return ExcludeSemantics(child: face);
    return Semantics(
      label: label,
      child: ExcludeSemantics(child: face),
    );
  }
}

class _RingPainter extends CustomPainter {
  final Color fill, ring;
  final double width;
  final bool dashed;
  _RingPainter({
    required this.fill,
    required this.ring,
    required this.width,
    required this.dashed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = fill);
    final p = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final inner = r - width / 2;
    if (!dashed) {
      canvas.drawCircle(c, inner, p);
      return;
    }
    const n = 14;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: inner),
        a,
        math.pi / n,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fill != fill ||
      old.ring != ring ||
      old.width != width ||
      old.dashed != dashed;
}

/// A face in a row of faces.
class Face {
  final String name;
  final FaceState state;
  const Face(this.name, [this.state = FaceState.open]);
}

/// A row of small rings. Big groups show [max] faces, then "+N".
class FaceRow extends StatelessWidget {
  final List<Face> faces;
  final int max;
  final double size;
  const FaceRow(this.faces, {super.key, this.max = 4, this.size = 26});

  @override
  Widget build(BuildContext context) {
    final shown = faces.length > max ? faces.take(max - 1).toList() : faces;
    final extra = faces.length - shown.length;
    final done = faces.where((f) => f.state == FaceState.done).length;
    return Semantics(
      label: '$done of ${faces.length} done',
      child: ExcludeSemantics(
        child: Wrap(
          spacing: 3,
          children: [
            for (final f in shown)
              FaceRing(FaceRing.letterOf(f.name), state: f.state, size: size),
            if (extra > 0) FaceRing('+$extra', size: size),
          ],
        ),
      ),
    );
  }
}

/// The group streak on a little pinned note: the mockup's `.sn`.
class StreakNote extends StatelessWidget {
  final int days;
  const StreakNote(this.days, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      label: '$days in a row',
      child: ExcludeSemantics(
        child: Transform.rotate(
          angle: 1.5 * math.pi / 180,
          child: SizedBox(
            width: 40,
            height: 49,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: 5,
                  child: Container(
                    width: 40,
                    height: 44,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      color: k.pop,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: k.shadow,
                      border: Border(top: BorderSide(color: k.rim)),
                    ),
                    child: HandText('$days', size: 25),
                  ),
                ),
                Positioned(
                  top: 0,
                  child: Container(
                    width: 6,
                    height: 11,
                    decoration: BoxDecoration(
                      color: k.dash,
                      borderRadius: BorderRadius.circular(2),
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

/// A quest's cover: a habit picture ("walk") or a sport ("sport:Run").
class QuestCover extends StatelessWidget {
  final String? cover;
  final String? habit;
  final double size;
  const QuestCover({super.key, this.cover, this.habit, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final c = cover;
    final radius = size >= 48 ? 12.0 : 10.0;
    if (c != null && c.startsWith('sport:')) {
      return ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SvgPicture.asset(
            'assets/sport_art/${c.substring(6)}.svg',
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    return HabitArt(shownPicture(c, habit), size: size, radius: radius);
  }
}
