import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../widgets/paper_button.dart';

/// Apple's white "Continue with Apple" button, in both modes: the Apple logo
/// before the label, sized as Apple's artwork on a 50-high button.
class AppleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const AppleSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => PaperButton(
    label: 'Continue with Apple',
    onPressed: onPressed,
    busy: busy,
    kind: PaperButtonKind.apple,
    leading: SizedBox(
      width: 13,
      height: 16,
      child: CustomPaint(painter: AppleLogoPainter(color: Colors.black)),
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
  Widget build(BuildContext context) => PaperButton(
    label: 'Continue with Google',
    onPressed: onPressed,
    busy: busy,
    kind: PaperButtonKind.google,
    leading: SvgPicture.asset(
      'assets/brand/google_g.svg',
      width: 20,
      height: 20,
    ),
  );
}

/// "Continue with email" on cream paper with blue ink, in both themes.
class EmailSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool busy;
  const EmailSignInButton({super.key, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => PaperButton(
    label: 'Continue with email',
    onPressed: onPressed,
    busy: busy,
    kind: PaperButtonKind.email,
    icon: Icons.mail_outline,
  );
}
