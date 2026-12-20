import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../../config/landscape.dart';
import '../../theme/glass.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/glass_list.dart';
import '../dev/dev_config_view.dart';
import 'provider_buttons.dart';

/// Signed-out screen: Continue with Apple (iPhone) or Google (Android), each
/// in the phone's own sheet, and Sign in with email in Logto's browser page.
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
    final muted = GlassTokens.of(context).muted;
    final isProd = auth.config.landscape == Landscape.raichu;
    final busy = auth.busy;
    final issue = auth.signInIssue;
    // Apple on iPhone, Google on Android.
    final provider = theme.platform == TargetPlatform.iOS
        ? SignInMethod.apple
        : SignInMethod.google;
    // While any sign-in runs, every button pauses (screen readers too).
    VoidCallback? start(SignInMethod m) =>
        busy == null ? () => auth.signInWith(m) : null;
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Column(
              children: [
                const Spacer(),
                GestureDetector(
                  onTap: _onLogoTap,
                  behavior: HitTestBehavior.opaque,
                  child: const BrandMark(wisp: 175, wordmark: 46),
                ),
                const SizedBox(height: 16),
                Text(
                  'Stake money on your habits.\nMiss one, it goes to charity.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                ),
                const Spacer(),
                if (!auth.config.socialSignIn) ...[
                  // Social sign-in off (AppConfig.socialSignIn): one button
                  // for Logto's browser page.
                  GlassButton(
                    label: 'Sign in',
                    busy: busy != null,
                    onPressed: () => auth.signIn(),
                  ),
                  const SizedBox(height: 12),
                  if (!isProd)
                    Text(
                      'Environment: ${auth.config.landscape.name}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                ] else ...[
                  if (issue != null) ...[
                    GlassBanner(
                      icon: Icons.cloud_off_rounded,
                      title: issue.message,
                      error: true,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (provider == SignInMethod.apple)
                    AppleSignInButton(
                      busy: busy == SignInMethod.apple,
                      onPressed: start(SignInMethod.apple),
                    )
                  else
                    GoogleSignInButton(
                      busy: busy == SignInMethod.google,
                      onPressed: start(SignInMethod.google),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: GlassButton(
                      label: 'Sign in with email',
                      secondary: true,
                      busy: busy == SignInMethod.email,
                      onPressed: start(SignInMethod.email),
                    ),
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
                  if (!isProd) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Environment: ${auth.config.landscape.name}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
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
