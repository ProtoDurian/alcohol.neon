import 'package:flutter/material.dart';

import '../theme/glass.dart';

/// Which paper a [PaperButton] is cut from.
enum PaperButtonKind {
  /// Sky blue paper: the one main action on a screen.
  primary,

  /// Warm paper with dark ink: a second action, such as Go back.
  secondary,

  /// Warm paper with red ink, such as Continue deletion.
  danger,
}

/// Button style B from the store billing mockups: matte paper lifted off the
/// page, with a grain, a light rim on top, a darker paper edge underneath and
/// a soft shadow. It sinks while pressed or busy. The same paper as the
/// sign-in screen's `RaisedPaperButton` (alcohol.neon#133), cut as the app's
/// action button. Billing screens only.
class PaperButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final PaperButtonKind kind;

  /// 36 high, for a button inside a card.
  final bool small;

  /// Shows the "opens outside the app" icon after the label.
  final bool external;

  const PaperButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.kind = PaperButtonKind.primary,
    this.small = false,
    this.external = false,
  });

  @override
  State<PaperButton> createState() => _PaperButtonState();
}

class _PaperButtonState extends State<PaperButton> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = widget.onPressed != null && !widget.busy;
    final off = widget.onPressed == null && !widget.busy;
    final pressed = _down || widget.busy;
    final paper = _PaperInk.of(widget.kind, dark, t);

    final fill = off
        ? paper.fill.withValues(alpha: 0.22)
        : pressed
        ? Color.lerp(paper.fill, Colors.black, 0.05)!
        : paper.fill;
    final ink = off ? t.muted : paper.ink;
    final radius = BorderRadius.circular(widget.small ? 10 : 13);
    final shadows = off
        ? const <BoxShadow>[]
        : pressed
        ? const [
            BoxShadow(
              color: Color(0x54000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ]
        : [
            BoxShadow(color: paper.edge, offset: const Offset(0, 1.5)),
            ...paper.lift,
          ];
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: ink,
      fontSize: widget.small ? 14 : 16,
      fontWeight: FontWeight.w600,
      height: 1.3,
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onPressed : null,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        child: AnimatedContainer(
          duration: GlassMotion.of(context, const Duration(milliseconds: 120)),
          transform: Matrix4.translationValues(0, pressed && !off ? 1.5 : 0, 0),
          constraints: BoxConstraints(minHeight: widget.small ? 36 : 50),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: radius,
            boxShadow: shadows,
            border: off ? Border.all(color: t.separator) : null,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (!off)
                  const Positioned.fill(
                    child: Opacity(
                      opacity: 0.45,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          image: DecorationImage(
                            image: AssetImage('assets/brand/grain.png'),
                            repeat: ImageRepeat.repeat,
                            scale: 2,
                            alignment: Alignment.topLeft,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!off && !pressed)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: ColoredBox(color: paper.rim),
                  ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.small ? 14 : 40,
                    vertical: widget.small ? 5 : 8,
                  ),
                  child: Row(
                    mainAxisSize: widget.small
                        ? MainAxisSize.min
                        : MainAxisSize.max,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          widget.label,
                          textAlign: TextAlign.center,
                          style: style,
                        ),
                      ),
                      if (widget.external) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.open_in_new_rounded, size: 18, color: ink),
                      ],
                    ],
                  ),
                ),
                if (widget.busy)
                  Positioned(
                    right: 14,
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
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

/// One kind of paper in one theme: its fill, ink, edge, rim and shadow.
class _PaperInk {
  final Color fill, ink, edge, rim;
  final List<BoxShadow> lift;
  const _PaperInk(this.fill, this.ink, this.edge, this.rim, this.lift);

  static const _navy = Color(0xFF14304A);

  static List<BoxShadow> _lift(bool dark, {required bool low}) {
    if (dark) {
      return low
          ? const [
              BoxShadow(
                color: Color(0x80000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
              BoxShadow(
                color: Color(0xB3000000),
                blurRadius: 14,
                offset: Offset(0, 6),
                spreadRadius: -5,
              ),
            ]
          : const [
              BoxShadow(
                color: Color(0x99000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
              BoxShadow(
                color: Color(0xCC000000),
                blurRadius: 24,
                offset: Offset(0, 12),
                spreadRadius: -8,
              ),
              BoxShadow(
                color: Color(0x2EB3E3FF),
                blurRadius: 26,
                spreadRadius: -2,
              ),
            ];
    }
    return low
        ? [
            BoxShadow(
              color: _navy.withValues(alpha: 0.14),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
            BoxShadow(
              color: _navy.withValues(alpha: 0.32),
              blurRadius: 12,
              offset: const Offset(0, 5),
              spreadRadius: -5,
            ),
          ]
        : [
            BoxShadow(
              color: _navy.withValues(alpha: 0.15),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
            BoxShadow(
              color: _navy.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 10),
              spreadRadius: -10,
            ),
            BoxShadow(
              color: _navy.withValues(alpha: 0.18),
              blurRadius: 12,
              offset: const Offset(0, 6),
              spreadRadius: -4,
            ),
          ];
  }

  static _PaperInk of(PaperButtonKind kind, bool dark, GlassTokens t) {
    if (kind == PaperButtonKind.primary) {
      return _PaperInk(
        t.accent,
        t.onAccent,
        Color.lerp(t.accent, Colors.black, 0.34)!,
        const Color(0x47FFFFFF),
        _lift(dark, low: false),
      );
    }
    final fill = dark ? const Color(0xFF48485C) : const Color(0xFFFFFCF4);
    final edge = dark ? const Color(0xFF1F1F2D) : const Color(0xFFE3DCCB);
    final rim = dark ? const Color(0x2BFFFFFF) : Colors.white;
    final ink = kind == PaperButtonKind.danger
        ? (dark ? const Color(0xFFFFB9B2) : const Color(0xFFB3261E))
        : (dark ? const Color(0xFFFFF3E2) : const Color(0xFF513523));
    return _PaperInk(fill, ink, edge, rim, _lift(dark, low: true));
  }
}
