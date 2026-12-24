import 'package:flutter/material.dart';

import 'colour_setting.dart';
import 'glass.dart';

/// The sign-in screen's open sky around its paper buttons: the glows behind
/// them and the colours of the lines above them, in light and dark.
class RaisedPaper {
  /// Glows behind the buttons, on top of the sky.
  final List<Glow> glows;

  /// Error and offline text above the buttons.
  final Color error;

  /// The "Environment: pichu" line: stronger than the usual muted grey.
  final Color environment;

  const RaisedPaper._({
    required this.glows,
    required this.error,
    required this.environment,
  });

  static const light = RaisedPaper._(
    glows: [
      (
        at: Alignment(-0.3, 0.6),
        size: Size(840, 660),
        color: Color(0x472BB7E3),
      ),
    ],
    error: Color(0xFFB91C1C),
    environment: Color(0xD93C3C43),
  );

  static final moonlit = RaisedPaper._(
    glows: [
      (
        at: const Alignment(0, 0.72),
        size: const Size(1240, 880),
        color: Paper.skyDark.coolGlow,
      ),
      (
        at: const Alignment(-0.1, 0.64),
        size: const Size(760, 600),
        color: const Color(0x1F5BD3F5),
      ),
    ],
    error: const Color(0xFFFFA3A3),
    environment: const Color(0xB3EBEBF5),
  );

  static RaisedPaper of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? moonlit : light;
}

/// A raised paper card, the Me and Settings mockup's: the glass fill, a soft
/// two-part shadow and a 1px light rim along the top edge. It doesn't clip,
/// so a picture such as Wisp can sit on its edge.
class PaperCard extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  final EdgeInsetsGeometry padding;

  /// Paints under the fill, such as the visit card's tint.
  final Gradient? gradient;

  /// The fill; the see-through glass by default.
  final Color? color;

  const PaperCard({
    super.key,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(22)),
    this.padding = EdgeInsets.zero,
    this.gradient,
    this.color,
  });

  static const _navy = Color(0xFF14304A);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? color ?? GlassTokens.of(context).fill : null,
        gradient: gradient,
        borderRadius: radius,
        boxShadow: dark
            ? const [
                BoxShadow(
                  color: Color(0x44000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
                BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                  spreadRadius: -8,
                ),
              ]
            : [
                BoxShadow(
                  color: _navy.withValues(alpha: 0.08),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
                BoxShadow(
                  color: _navy.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                  spreadRadius: -8,
                ),
              ],
      ),
      child: CustomPaint(
        foregroundPainter: _Rim(
          radius,
          dark ? const Color(0x26FFFFFF) : Colors.white,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The card's top rim: the 1px sliver between its outline and the outline
/// moved down 1px, so it follows the rounded corners.
class _Rim extends CustomPainter {
  final BorderRadius radius;
  final Color color;
  const _Rim(this.radius, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final outer = radius.toRRect(Offset.zero & size);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(outer),
        Path()..addRRect(outer.shift(const Offset(0, 1))),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.color != color || old.radius != radius;
}

/// The tints of a [PaperTile]: sky, amber, rose and sand, and Strava's
/// orange, from the Me and Settings mockup.
enum PaperTint {
  sky(
    Color(0xFFD4EFFF),
    Color(0xFF235B82),
    Color(0xFF215078),
    Color(0xFFB3E3FF),
  ),
  amber(
    Color(0xFFFFE4B1),
    Color(0xFF944C23),
    Color(0xFF5D3A29),
    Color(0xFFFFC078),
  ),
  rose(
    Color(0xFFFBDCD2),
    Color(0xFFA03A2C),
    Color(0xFF5F3338),
    Color(0xFFFFB9B2),
  ),
  sand(
    Color(0xFFEEE3D1),
    Color(0xFF6F5747),
    Color(0xFF4C4C5F),
    Color(0xFFDDD3C8),
  ),
  strava(Color(0xFFE04400), Colors.white, Color(0xFFC93D00), Colors.white);

  const PaperTint(this.light, this.lightIcon, this.dark, this.darkIcon);
  final Color light, lightIcon, dark, darkIcon;
}

/// A tinted rounded square behind a coloured icon, for rows on a
/// [PaperCard].
class PaperTile extends StatelessWidget {
  final IconData icon;
  final PaperTint tint;
  const PaperTile(this.icon, this.tint, {super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? tint.dark : tint.light,
        borderRadius: const BorderRadius.all(Radius.circular(10)),
      ),
      child: SizedBox.square(
        dimension: 32,
        child: Icon(
          icon,
          size: 20,
          color: dark ? tint.darkIcon : tint.lightIcon,
        ),
      ),
    );
  }
}
