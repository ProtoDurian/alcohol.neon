import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'auth/auth_service.dart';
import 'config/app_config.dart';
import 'config/quests_feature.dart';
import 'config/stakes_feature.dart';
import 'core/launch_timeline.dart';
import 'core/navigation.dart';
import 'features/nfc/invite_handoff.dart';
import 'features/nfc/nfc_deep_links.dart';
import 'features/dashboard/row_hint.dart';
import 'features/root/root_view.dart';
import 'networking/api_client.dart';
import 'services/push_service.dart';
import 'session/session_controller.dart';
import 'theme/app_theme.dart';
import 'auth/native/social_credentials.dart';
import 'theme/appearance_setting.dart';
import 'theme/colour_setting.dart';

void main() async {
  LaunchTimeline.start();
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled tagline font's licence, for the app's licence page.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/Gaegu-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Gaegu'], text);
  });
  // Independent local reads; run them together.
  await Future.wait([
    AppConfig.load(),
    GoogleSetup.load(),
    AppearanceSetting.instance.load(),
    RowHint.instance.load(),
    QuestsFeature.instance.load(),
    StakesFeature.instance.load(),
  ]);
  LaunchTimeline.mark('config-loaded');
  // Not awaited: a slow Firebase start must not hold up Today.
  unawaited(PushService.instance.init(AppConfig.current.firebase));
  // Not awaited: Today starts on the last answer. The install handoff waits.
  final signedOut = ApiClient(
    baseUrl: AppConfig.current.zincBaseUrl,
    tokenProvider: () async => null,
  );
  final questsKnown = QuestsFeature.instance.refresh(signedOut);
  unawaited(StakesFeature.instance.refresh(signedOut));
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService(AppConfig.current)),
        // Built once from AuthService; owns the zinc repositories + bootstrap state.
        ChangeNotifierProxyProvider<AuthService, SessionController>(
          create: (ctx) => SessionController(ctx.read<AuthService>()),
          update: (ctx, auth, previous) => previous ?? SessionController(auth),
        ),
        // Parks /t/{tagId} Universal/App Links until the session is ready
        // (consumed by NfcTapListener inside the authed shell).
        ChangeNotifierProvider(
          create: (_) {
            final links = NfcDeepLinkService()
              ..start(
                AppConfig.current.nfcTagBaseUrl,
                inviteBase: AppConfig.current.inviteLinkBaseUrl,
                quests: QuestsFeature.instance,
              );
            // An invite tapped before the app was installed, where quests
            // are on (argon carries it there only). Waits a few seconds for
            // zinc at most, then goes on the kept answer.
            final handoff = InviteHandoff.instance;
            links.onInviteOpened = handoff.clear;
            questsKnown
                .timeout(const Duration(seconds: 5), onTimeout: () => null)
                .then((answer) async {
                  final quests =
                      answer ?? (QuestsFeature.instance.value ? true : null);
                  final uri = await handoff.pendingIf(quests, links.hosts);
                  if (uri != null) links.receive(uri);
                });
            return links;
          },
        ),
      ],
      child: const AlcoholNeonApp(),
    ),
  );
}

class AlcoholNeonApp extends StatefulWidget {
  const AlcoholNeonApp({super.key});

  @override
  State<AlcoholNeonApp> createState() => _AlcoholNeonAppState();
}

class _AlcoholNeonAppState extends State<AlcoholNeonApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final AuthService _auth;
  late AuthStatus _lastStatus;

  @override
  void initState() {
    super.initState();
    // One-time attach: the AuthService instance is created once in main() and
    // never replaced, and read() registers no dependency anyway.
    _auth = context.read<AuthService>();
    _auth.addListener(_onAuthChanged);
    _lastStatus = _auth.status;
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  /// When the session ends, RootView swaps to the signed-out shell — but that
  /// swap happens *underneath* any routes pushed on the root navigator (profile,
  /// habit editor, vacations, …). Pop back to the first route so the signed-out
  /// experience is actually visible, whatever screen the user was on.
  void _onAuthChanged() {
    final status = _auth.status;
    if (_lastStatus == AuthStatus.authenticated &&
        status != AuthStatus.authenticated) {
      _navigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
    _lastStatus = status;
  }

  @override
  Widget build(BuildContext context) {
    final appearance = AppearanceSetting.instance;
    return ListenableBuilder(
      listenable: appearance,
      builder: (_, _) => MaterialApp(
        title: 'LazyTax',
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        navigatorObservers: [routeObserver],
        theme: AppTheme.lightFor(AppColour.sky),
        darkTheme: AppTheme.darkFor(AppColour.sky),
        themeMode: appearance.value,
        // Status bar icons follow the app's theme, not the phone's, so a
        // Light choice on a dark phone doesn't get white icons on white.
        builder: (context, child) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
              statusBarBrightness: dark ? Brightness.dark : Brightness.light,
              systemNavigationBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
            ),
            child: StakesScope(child: child!),
          );
        },
        home: const RootView(),
      ),
    );
  }
}
