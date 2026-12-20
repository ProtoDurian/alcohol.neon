import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../theme/glass.dart';

/// Apple's "Continue with Apple" button, drawn to Apple's system button:
/// white on dark, black on light, fully rounded, the Apple logo before the
/// label. It grows with large text and keeps its label while busy, with a
/// spinner at the trailing edge.
class AppleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const AppleSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Colors.black : Colors.white;
    return _ProviderButton(
      label: 'Continue with Apple',
      onPressed: onPressed,
      busy: busy,
      background: dark ? Colors.white : Colors.black,
      foreground: fg,
      leading: SizedBox(
        width: 17,
        height: 21,
        child: CustomPaint(painter: AppleLogoPainter(color: fg)),
      ),
      textStyle: TextStyle(
        color: fg,
        // Apple's artwork: the label is 43% of the 50pt button's height.
        fontSize: 21,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.4,
      ),
    );
  }
}

/// Google's light "Continue with Google" button, per Google's branding: a
/// white pill with a #747775 edge, the full-colour G and Google Sans Medium.
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const GoogleSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => _ProviderButton(
    label: 'Continue with Google',
    onPressed: onPressed,
    busy: busy,
    background: Colors.white,
    foreground: const Color(0xFF1F1F1F),
    border: const Color(0xFF747775),
    leading: SvgPicture.asset(
      'assets/brand/google_g.svg',
      width: 22,
      height: 22,
    ),
    textStyle: const TextStyle(
      fontFamily: 'GoogleSans',
      color: Color(0xFF1F1F1F),
      fontSize: 17,
      fontWeight: FontWeight.w500,
    ),
  );
}

class _ProviderButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Color background, foreground;
  final Color? border;
  final Widget leading;
  final TextStyle textStyle;
  const _ProviderButton({
    required this.label,
    required this.onPressed,
    required this.busy,
    required this.background,
    required this.foreground,
    required this.leading,
    required this.textStyle,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        scale: 0.96,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
          decoration: ShapeDecoration(
            color: background,
            shape: StadiumBorder(
              side: border == null
                  ? BorderSide.none
                  : BorderSide(color: border!),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  leading,
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: textStyle,
                    ),
                  ),
                ],
              ),
              if (busy)
                Positioned(
                  right: -24,
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foreground,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
