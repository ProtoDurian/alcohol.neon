import 'package:flutter/material.dart';

import '../theme/colour_setting.dart';
import '../theme/glass.dart';

/// Which paper a [PaperButton] is cut from.
enum PaperButtonKind {
  /// Sky blue paper: the one main action on a screen.
  primary,

  /// Warm paper with dark ink: a second action, such as Go back.
  secondary,

  /// Warm paper with red ink, such as Continue deletion.
  danger,

  /// Apple's white "Continue with Apple" paper, black ink (Apple's rules).
  apple,

  /// Google's neutral #F2F2F2 paper, Google Sans ink (Google's rules).
  google,

  /// Sign-in's "Continue with email": cream paper with blue ink, in both
  /// themes.
  email,
}

/// Button style B from the store billing mockups: matte paper lifted off the
/// page, with a grain, a light rim on top, a darker paper edge underneath and
/// a soft shadow. It sinks while pressed or busy.
///
/// The one button style in the app: every filled button, from Add a habit to
/// the sign-in buttons. Text links and icon-only buttons are not buttons of
/// this kind.
class PaperButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final PaperButtonKind kind;

  /// 36 high, for a button inside a card.
  final bool small;

  /// Shows the "opens outside the app" icon after the label.
  final bool external;

  /// An icon before the label, such as the plus on Add a habit.
  final IconData? icon;

  /// A picture before the label, such as a sign-in provider's logo.
  final Widget? leading;

  /// What a screen reader says, when it should say more than [label].
  final String? semanticLabel;

  /// As wide as the space it gets. False: as wide as its label.
  final bool expand;

  /// The label's colour while it can't be tapped; muted by default.
  final Color? offInk;

  const PaperButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.kind = PaperButtonKind.primary,
    this.small = false,
    this.external = false,
    this.icon,
    this.leading,
    this.semanticLabel,
    this.expand = true,
    this.offInk,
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

    // Sign-in buttons keep their paper and ink while busy or paused; only
    // the shadow changes.
    final keep = paper.offEdge != null;
    final fill = keep
        ? paper.fill
        : off
        ? paper.fill.withValues(alpha: 0.22)
        : pressed
        ? Color.lerp(paper.fill, Colors.black, 0.05)!
        : paper.fill;
    final ink = off && !keep ? (widget.offInk ?? t.muted) : paper.ink;
    final radius = BorderRadius.circular(widget.small ? 10 : 13);
    final shadows = off
        ? [
            if (paper.offEdge case final edge?) ...[
              BoxShadow(color: edge, offset: const Offset(0, 1)),
              const BoxShadow(
                color: Color(0x33000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ]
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
      fontFamily: paper.font,
      fontSize: widget.small ? 14 : 16,
      fontWeight: paper.weight,
      letterSpacing: paper.spacing,
      height: 1.3,
    );
    final lead =
        widget.leading ??
        (widget.icon == null
            ? null
            : Icon(
                widget.icon,
                size: widget.small ? 18 : paper.iconSize,
                color: ink,
              ));

    final button = Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel ?? widget.label,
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
            border: off && !keep ? Border.all(color: t.separator) : null,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if ((!off || keep) && paper.grain)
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
                    horizontal: widget.small
                        ? 14
                        : widget.expand
                        ? 40
                        : 22,
                    vertical: widget.small ? 5 : 8,
                  ),
                  child: Row(
                    mainAxisSize: widget.small || !widget.expand
                        ? MainAxisSize.min
                        : MainAxisSize.max,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (lead != null) ...[
                        lead,
                        SizedBox(width: widget.small ? 6 : 10),
                      ],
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
    if (!widget.expand || widget.small) return button;
    // In a row or other unbounded space it can't stretch: fit the label.
    return LayoutBuilder(
      builder: (context, c) => c.hasBoundedWidth
          ? button
          : PaperButton(
              key: widget.key,
              label: widget.label,
              onPressed: widget.onPressed,
              busy: widget.busy,
              kind: widget.kind,
              external: widget.external,
              icon: widget.icon,
              leading: widget.leading,
              semanticLabel: widget.semanticLabel,
              expand: false,
            ),
    );
  }
}

/// One kind of paper in one theme: its fill, ink, edge, rim and shadow.
class _PaperInk {
  final Color fill, ink, edge, rim;
  final List<BoxShadow> lift;

  /// Brand papers (Apple, Google) are plain: no grain.
  final bool grain;

  /// The brand's own font, or null for the app's.
  final String? font;
  final FontWeight weight;
  final double? spacing;
  final double iconSize;

  /// Sign-in papers: the edge under a paused button, which keeps its paper.
  final Color? offEdge;
  const _PaperInk(
    this.fill,
    this.ink,
    this.edge,
    this.rim,
    this.lift, {
    this.grain = true,
    this.font,
    this.weight = FontWeight.w600,
    this.spacing,
    this.iconSize = 22,
    this.offEdge,
  });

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
    if (kind == PaperButtonKind.apple || kind == PaperButtonKind.google) {
      final apple = kind == PaperButtonKind.apple;
      return _PaperInk(
        apple ? Colors.white : const Color(0xFFF2F2F2),
        apple ? Colors.black : const Color(0xFF1F1F1F),
        dark ? const Color(0xFFAEBCCB) : const Color(0xFFD5DEE6),
        Colors.white,
        // The sign-in buttons sit high on the open sky.
        _lift(dark, low: false),
        grain: false,
        font: apple ? null : 'GoogleSans',
        weight: FontWeight.w500,
        spacing: apple ? -0.3 : null,
        offEdge: dark ? const Color(0xFFAEBCCB) : const Color(0xFFD5DEE6),
      );
    }
    if (kind == PaperButtonKind.email) {
      return _PaperInk(
        dark ? const Color(0xFFF7F1E6) : Paper.skyLight.glass,
        dark ? const Color(0xFF1D4668) : Paper.skyLight.link,
        dark ? const Color(0xFFC8BBA2) : const Color(0xFFE3DCCB),
        Colors.white,
        _lift(dark, low: false),
        spacing: -0.1,
        iconSize: 20,
        offEdge: dark ? const Color(0xFFAEBCCB) : const Color(0xFFD5DEE6),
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
