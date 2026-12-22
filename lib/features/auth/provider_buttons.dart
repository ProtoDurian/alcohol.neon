import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../theme/glass.dart';
import '../../theme/raised_paper.dart';

/// Apple's white "Continue with Apple" button, in both modes: the Apple logo
/// before the label, sized as Apple's artwork on a 50-high button.
class AppleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const AppleSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => RaisedPaperButton(
    label: 'Continue with Apple',
    onPressed: onPressed,
    busy: busy,
    fill: Colors.white,
    foreground: Colors.black,
    edge: RaisedPaper.of(context).providerEdge,
    leading: SizedBox(
      width: 13,
      height: 16,
      child: CustomPaint(painter: AppleLogoPainter(color: Colors.black)),
    ),
    textStyle: const TextStyle(
      color: Colors.black,
      fontSize: 16,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.3,
    ),
  );
}

/// Google's neutral "Continue with Google" button, per Google's branding:
/// #F2F2F2 with no outline, the full-colour G and Google Sans Medium.
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const GoogleSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => RaisedPaperButton(
    label: 'Continue with Google',
    onPressed: onPressed,
    busy: busy,
    fill: const Color(0xFFF2F2F2),
    foreground: const Color(0xFF1F1F1F),
    edge: RaisedPaper.of(context).providerEdge,
    leading: SvgPicture.asset(
      'assets/brand/google_g.svg',
      width: 20,
      height: 20,
    ),
    textStyle: const TextStyle(
      fontFamily: 'GoogleSans',
      color: Color(0xFF1F1F1F),
      fontSize: 16,
      fontWeight: FontWeight.w500,
    ),
  );
}

/// "Continue with email" on grained paper, with a light top edge.
class EmailSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const EmailSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final paper = RaisedPaper.of(context);
    return RaisedPaperButton(
      label: 'Continue with email',
      onPressed: onPressed,
      busy: busy,
      fill: paper.paper,
      foreground: paper.ink,
      edge: paper.paperEdge,
      rim: paper.rim,
      grain: true,
      leading: Icon(Icons.mail_outline, size: 20, color: paper.ink),
      textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
        color: paper.ink,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
    );
  }
}

/// A matte paper button raised off the sky: a soft shadow, a solid paper
/// edge just below, radius 13. It drops 1.5 while pressed or loading, with a
/// spinner at the trailing edge, and sits lower while another button loads.
/// It grows with large text.
class RaisedPaperButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Color fill, foreground, edge;
  final Color? rim;
  final bool grain;
  final Widget leading;
  final TextStyle textStyle;
  const RaisedPaperButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.busy,
    required this.fill,
    required this.foreground,
    required this.edge,
    required this.leading,
    required this.textStyle,
    this.rim,
    this.grain = false,
  });

  @override
  State<RaisedPaperButton> createState() => _RaisedPaperButtonState();
}

class _RaisedPaperButtonState extends State<RaisedPaperButton> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.busy;
    final pressed = _down || widget.busy;
    final paper = RaisedPaper.of(context);
    const radius = BorderRadius.all(Radius.circular(13));
    final shadows = pressed
        ? const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ]
        : [
            if (enabled) ...[
              BoxShadow(color: widget.edge, offset: const Offset(0, 1.5)),
              ...paper.lift,
            ] else ...[
              BoxShadow(color: paper.providerEdge, offset: const Offset(0, 1)),
              const BoxShadow(
                color: Color(0x33000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ];
    final duration = GlassMotion.of(context, const Duration(milliseconds: 120));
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
          duration: duration,
          transform: Matrix4.translationValues(0, pressed ? 1.5 : 0, 0),
          constraints: const BoxConstraints(minHeight: 50),
          decoration: BoxDecoration(
            color: widget.fill,
            borderRadius: radius,
            boxShadow: shadows,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.grain)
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
                if (widget.rim != null && enabled && !pressed)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: ColoredBox(color: widget.rim!),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 44,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      widget.leading,
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          widget.label,
                          textAlign: TextAlign.center,
                          style: widget.textStyle.copyWith(height: 1.43),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.busy)
                  Positioned(
                    right: 18,
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: widget.foreground,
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
