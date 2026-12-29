import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../theme/glass.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';

import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../auth/email_sign_in_view.dart';
import '../auth/sign_in_view.dart';
import '../auth/username_view.dart';
import 'authed_gate.dart';

/// Switches between signed-in and signed-out experiences based on auth state.
class RootView extends StatelessWidget {
  const RootView({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    // A new user's first Apple or Google sign-in waits for a username.
    final prompt = auth.usernamePrompt;
    if (prompt != null) return UsernameView(prompt: prompt);
    // In-app email sign-in: the email and code screens.
    final email = auth.emailFlow;
    if (email != null) return EmailSignInView(flow: email);
    switch (auth.status) {
      case AuthStatus.loading:
        return const GlassLoadingScreen.launch();
      case AuthStatus.unauthenticated:
        return const SignInView();
      case AuthStatus.authenticated:
        return const AuthedGate();
      case AuthStatus.failed:
        // A failed sign-in shows its message above the sign-in buttons, and
        // the next attempt runs there too; a session that could not be
        // restored offers Try again.
        return auth.signInIssue != null ||
                (auth.busy != null && auth.config.socialSignIn)
            ? const SignInView()
            : const _AuthFailedView();
    }
  }
}

class _AuthFailedView extends StatelessWidget {
  const _AuthFailedView();

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthService>();
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ErrorPage(
            problem:
                auth.lastError ??
                Problem.local('Sign-in failed', type: 'neon:auth'),
            screen: 'sign_in_restore',
            doing: 'sign in',
            onRetry: auth.signIn,
          ),
        ),
      ),
    );
  }
}
