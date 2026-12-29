import 'package:flutter/material.dart';

import '../../core/error_words.dart';
import '../../core/problem.dart';
import '../../theme/glass.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';

import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../../session/session_controller.dart';
import '../dashboard/dashboard_view.dart';
import '../nfc/nfc_deep_links.dart';
import '../../widgets/wisp.dart';
import '../visit/flight.dart';
import '../visit/visit_card.dart';

/// Shown once the user is authenticated. Runs the session bootstrap, then shows
/// Today (or the bootstrap error).
class AuthedGate extends StatefulWidget {
  const AuthedGate({super.key});

  @override
  State<AuthedGate> createState() => _AuthedGateState();
}

class _AuthedGateState extends State<AuthedGate> {
  @override
  void initState() {
    super.initState();
    // Kick off after the first frame so the provider is safely readable.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<SessionController>().bootstrap();
      precacheImage(visitWisp, context);
      Wisp.preload(WispPose.sitting).ignore();
      precacheImage(visitButterfly, context);
      precacheImage(flightOpen, context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    switch (session.phase) {
      case SessionPhase.idle:
      case SessionPhase.bootstrapping:
        return const GlassLoadingScreen.launch();
      case SessionPhase.ready:
        // This sign-in linked an existing account: say so once.
        final notice = context.read<AuthService>().takeLinkNotice();
        if (notice != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) showGlassToast(context, notice);
          });
        }
        // NfcTapListener consumes a pending /t/{tagId} link (NFC tap) once the
        // session is usable, pushing the tap-to-complete screen.
        return const NfcTapListener(child: DashboardView());
      case SessionPhase.error:
        return _BootstrapError(session: session);
    }
  }
}

class _BootstrapError extends StatelessWidget {
  final SessionController session;
  const _BootstrapError({required this.session});

  @override
  Widget build(BuildContext context) {
    final problem =
        session.error ??
        Problem.local('Session bootstrap failed', type: 'neon:bootstrap');
    void signOut() => context.read<AuthService>().signOut();
    final signedOut =
        ErrorWords.of(problem).scenario == ErrorScenario.signedOut;
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ErrorPage(
                  problem: problem,
                  screen: 'app_start',
                  doing: 'open LazyTax',
                  onRetry: session.bootstrap,
                  actions: {ErrorAction.signIn: signOut},
                ),
              ),
              // Escape hatch when the failure is auth-related but not a 401
              // (a token that "Try again" can't recover): re-authenticate.
              if (!signedOut)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassTextButton(
                    label: 'Sign out',
                    muted: true,
                    onPressed: signOut,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
