import 'package:alcohol_neon/auth/session_storage.dart';
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/dev_overrides.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/main.dart' as app;
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/widgets/app_loader.dart';
import 'package:alcohol_neon/widgets/glass_tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'logto_password_sign_in.dart';

/// A pichu QA account handed to the test by the workflow
/// (.github/workflows/android-e2e.yaml) through `--dart-define-from-file`.
/// Emails and passwords live only in GitHub Actions secrets.
class QaAccount {
  /// `qa1`, `qa2` or `qa3`.
  final String name;
  final String email;
  final String password;
  const QaAccount._(this.name, this.email, this.password);

  /// The account picked in the workflow's `account` input.
  static const primary = QaAccount._(
    String.fromEnvironment('QA_ACCOUNT'),
    String.fromEnvironment('QA_EMAIL'),
    String.fromEnvironment('QA_PASSWORD'),
  );

  /// The account picked in the `peer_account` input (for friend tests);
  /// [isSet] is false when the input was `none`.
  static const peer = QaAccount._(
    String.fromEnvironment('QA_PEER_ACCOUNT'),
    String.fromEnvironment('QA_PEER_EMAIL'),
    String.fromEnvironment('QA_PEER_PASSWORD'),
  );

  bool get isSet => email.isNotEmpty && password.isNotEmpty;

  /// Logto user ID, which zinc uses as the user ID too.
  String get userId => const {
    'qa1': '3eb3xc56rr8f', // Free
    'qa2': 'bodlzmthn111', // Pro
    'qa3': '541u311agso9', // Ultimate
  }[name]!;

  @override
  String toString() => name; // never the email or password
}

/// Starts the test binding; call once at the top of `main()`.
IntegrationTestWidgetsFlutterBinding initQaBinding() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Draw every frame, so the screen recording shows what the test does.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  return binding;
}

/// Signs [account] in without the browser, starts the app and waits for
/// Today to load. See [logtoPasswordSignIn] for how sign-in works.
Future<void> launchSignedIn(
  WidgetTester tester, {
  QaAccount account = QaAccount.primary,
}) async {
  if (!account.isSet) {
    fail(
      'No QA account was passed to this build. Run it through '
      'scripts/e2e/run-android.sh (see docs/android-e2e.md).',
    );
  }
  final pkg = (await PackageInfo.fromPlatform()).packageName;
  final config = await AppConfig.resolveForPackage(
    pkg,
    await DevOverrides.load(),
  );
  final tokens = await logtoPasswordSignIn(
    endpoint: config.logtoEndpoint,
    appId: config.logtoAppId,
    redirectUri: config.redirectUri,
    scopes: config.scopes,
    resource: config.zincResource,
    email: account.email,
    password: account.password,
  );
  // The SDK reads these keys at launch; with no access token saved, it
  // fetches a zinc token with the refresh token, as after a normal sign-in.
  final storage = SessionStorage();
  await storage.write(key: 'logto_id_token', value: tokens.idToken);
  await storage.write(key: 'logto_refresh_token', value: tokens.refreshToken);
  await storage.delete(key: 'logto_access_token');

  app.main();
  await waitFor(tester, find.byType(GlassTabBar), timeout: _launchTimeout);
  final session = tester
      .element(find.byType(DashboardView))
      .read<SessionController>();
  expect(session.userId, account.userId, reason: 'signed in as $account');
  await waitForLoaders(tester);
}

const _launchTimeout = Duration(seconds: 60);

/// Pumps frames until [finder] finds something, or fails after [timeout].
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      fail('Timed out after ${timeout.inSeconds}s waiting for $finder');
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Pumps frames until [finder] finds nothing, or fails after [timeout].
Future<void> waitForGone(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isNotEmpty) {
    if (DateTime.now().isAfter(end)) {
      fail('Timed out after ${timeout.inSeconds}s waiting for $finder to go');
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Waits until no loading spinner is on screen.
Future<void> waitForLoaders(
  WidgetTester tester, {
  Duration timeout = const Duration(seconds: 30),
}) => waitForGone(
  tester,
  find.byType(AppLoader, skipOffstage: true),
  timeout: timeout,
);

/// Taps the home tab labelled [label] (`Today`, `Friends` or `Me`).
Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(GlassTabBar), matching: find.text(label)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await waitForLoaders(tester);
}

bool _surfaceConverted = false;

/// Saves a screenshot named [name]; the workflow uploads it as
/// `screenshots/<name>.png`. Lets the screen settle for [settle] first.
Future<void> screenshot(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String name, {
  Duration settle = const Duration(milliseconds: 800),
}) async {
  if (!_surfaceConverted) {
    // Android draws Flutter onto a surface that can't be read back; this
    // switches it to one that can (once per run).
    await binding.convertFlutterSurfaceToImage();
    _surfaceConverted = true;
  }
  await tester.pump(settle);
  await binding.takeScreenshot(name);
}
