import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../../config/landscape.dart';
import '../../config/stakes_feature.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../theme/raised_paper.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/glass_list.dart';
import '../dev/dev_config_view.dart';
import 'provider_buttons.dart';

/// Signed-out screen: Continue with Apple (iPhone only) and Google, each
/// in the phone's own sheet, and Continue with email in Logto's browser page,
/// as raised paper buttons on the open sky.
class SignInView extends StatefulWidget {
  const SignInView({super.key});

  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  // Secret dev-menu entry: 7 taps on the logo (resets after a 2s pause).
  int _logoTaps = 0;
  Timer? _tapReset;

  // "Account deleted." and the like, for 4 seconds under the buttons.
  String? _notice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    _notice = context.read<AuthService>().takeSignedOutNotice();
    if (_notice != null) {
      _noticeTimer = Timer(
        const Duration(seconds: 4),
        () => setState(() => _notice = null),
      );
    }
  }

  void _onLogoTap() {
    _tapReset?.cancel();
    _tapReset = Timer(const Duration(seconds: 2), () => _logoTaps = 0);
    if (++_logoTaps >= 7) {
      _logoTaps = 0;
      _tapReset?.cancel();
      openDevConfig(context, requirePassword: false);
    }
  }

  @override
  void dispose() {
    _tapReset?.cancel();
    _noticeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final theme = Theme.of(context);
    final isProd = auth.config.landscape == Landscape.raichu;
    final busy = auth.busy;
    final issue = auth.signInIssue;
    // iPhone: Apple, then Google. Android: Google only.
    final apple = theme.platform == TargetPlatform.iOS;
    // While any sign-in runs, every button pauses (screen readers too).
    VoidCallback? start(SignInMethod m) =>
        busy == null ? () => auth.signInWith(m) : null;
    final paper = RaisedPaper.of(context);
    final env = Text(
      'Environment: ${auth.config.landscape.name}',
      style: theme.textTheme.bodySmall?.copyWith(
        color: paper.environment,
        fontSize: 12,
        height: 1.33,
      ),
    );
    return AmbientBackdrop(
      // The open Sky sky, whatever colour the app is set to.
      accent: AppColour.sky.accent(theme.brightness),
      glows: paper.glows,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // No fields here: a keyboard still closing from the screen before
        // must not squeeze the buttons.
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Column(
              children: [
                const Spacer(flex: 9),
                GestureDetector(
                  onTap: _onLogoTap,
                  behavior: HitTestBehavior.opaque,
                  child: const BrandMark(wisp: 175, wordmark: 46),
                ),
                const SizedBox(height: 16),
                const SignInTagline(),
                const Spacer(flex: 14),
                if (!auth.config.socialSignIn) ...[
                  // Social sign-in off (AppConfig.socialSignIn): one button
                  // for Logto's browser page.
                  GlassButton(
                    label: 'Sign in',
                    busy: busy != null,
                    onPressed: () => auth.signIn(),
                  ),
                  if (!isProd) ...[const SizedBox(height: 12), env],
                ] else ...[
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Column(
                        children: [
                          if (apple) ...[
                            AppleSignInButton(
                              busy: busy == SignInMethod.apple,
                              onPressed: start(SignInMethod.apple),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (auth.offersGoogle) ...[
                            GoogleSignInButton(
                              busy: busy == SignInMethod.google,
                              onPressed: start(SignInMethod.google),
                            ),
                            const SizedBox(height: 16),
                          ],
                          EmailSignInButton(
                            busy: busy == SignInMethod.email,
                            onPressed: start(SignInMethod.email),
                          ),
                        ],
                      ),
                      // The message floats 16 above the buttons, so nothing
                      // else on the screen moves when it shows.
                      if (issue != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          child: FractionalTranslation(
                            translation: const Offset(0, -1),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  issue.message,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: paper.error,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    height: 1.43,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    child: _notice == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: _Notice(_notice!),
                          ),
                  ),
                  // Env label on every landscape except prod (raichu).
                  if (!isProd) ...[const SizedBox(height: 24), env],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Prove it. Stake it. Stick to it." in Gaegu Bold (the middle phrase is
/// [NoStakeWords.tagline] while stakes are off), the hand of the LazyTax
/// wordmark. Like the wordmark, it keeps the Sky brand colours in every app
/// colour. Each phrase holds together, so a narrow phone wraps between them.
class SignInTagline extends StatelessWidget {
  const SignInTagline({super.key});

  /// [words] joined by no-break spaces. Flutter's wordSpacing skips those,
  /// so each gets the same -4 as letter spacing.
  static TextSpan _phrase(String words, Color color) {
    final parts = words.split(' ');
    return TextSpan(
      style: TextStyle(color: color),
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            const TextSpan(
              text: '\u00A0',
              style: TextStyle(letterSpacing: 0.2 - 4),
            ),
          TextSpan(text: parts[i]),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final brand = Theme.of(context).brightness == Brightness.dark
        ? Paper.skyDark
        : Paper.skyLight;
    return Text.rich(
      TextSpan(
        children: [
          _phrase('Prove it.', brand.ink),
          const TextSpan(text: ' '),
          _phrase(
            StakesScope.on(context) ? 'Stake it.' : NoStakeWords.tagline,
            brand.ink,
          ),
          const TextSpan(text: ' '),
          _phrase('Stick to it.', brand.link),
        ],
      ),
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: 'Gaegu',
        fontSize: 25,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: 0.2,
        wordSpacing: -4,
      ),
    );
  }
}

/// A notice in the glass toast's style (see showGlassToast), placed in the
/// layout so it never covers the buttons.
class _Notice extends StatelessWidget {
  final String text;
  const _Notice(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: ShapeDecoration(
          color: dark ? const Color(0xF0242428) : const Color(0xF2FFFFFF),
          shape: StadiumBorder(
            side: BorderSide(color: GlassTokens.of(context).edge, width: 0.5),
          ),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
