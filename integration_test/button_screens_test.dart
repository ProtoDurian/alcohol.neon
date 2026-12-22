// The app's main screens with their buttons, one screenshot each, on a real
// phone or simulator: sign-in, Today empty and with habits, Add habit,
// Friends, Settings and Vacations. A fake zinc stands in for the network: no
// account.
//
// Android: scripts/e2e/run-android.sh integration_test/button_screens_test.dart --account none
// iOS simulator: flutter drive --driver test_driver/integration_test.dart \
//   --target integration_test/button_screens_test.dart --flavor pichu
import 'dart:io';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/core/date_format.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/features/auth/sign_in_view.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/friends/friends_view.dart';
import 'package:alcohol_neon/features/habit/create_habit_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/settings/settings_view.dart';
import 'package:alcohol_neon/features/vacation/vacation_list_view.dart';
import 'package:alcohol_neon/services/notification_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../test/support/session_harness.dart';
import 'support/qa.dart' show initQaBinding;

String _day(int fromToday) =>
    formatStandardDate(DateTime.now().add(Duration(days: fromToday)));

Future<http.Response?> _fake(http.Request r) async {
  final path = r.url.path;
  if (path.endsWith('/Friend/user-1')) {
    return jsonResponse([
      {'userId': 'u-sam', 'username': 'sam'},
    ]);
  }
  if (path.endsWith('/Friend/user-1/requests')) {
    return jsonResponse({
      'incoming': [
        {'requestId': 'r-priya', 'userId': 'u-priya', 'username': 'priya'},
      ],
      'outgoing': <Object>[],
    });
  }
  if (path.endsWith('/Vacation/user-1')) {
    return jsonResponse([
      {
        'id': 'v1',
        'startDate': _day(30),
        'endDate': _day(34),
        'timezone': 'Asia/Singapore',
      },
    ]);
  }
  return null;
}

void main() {
  final binding = initQaBinding();
  final platform = Platform.isIOS ? 'ios' : 'android';

  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  var converted = false;
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.isAndroid && !converted) {
      await binding.convertFlutterSurfaceToImage();
      converted = true;
    }
    await wait(tester, 800);
    await binding.takeScreenshot('$name-$platform');
  }

  setUpAll(() async {
    await loadHarnessConfig();
    NotificationService.instance.skipPermissionAsk();
    CreateHabitView.askNotifications = () async => true;
  });

  Future<void> show(
    WidgetTester tester,
    String name,
    Widget home, {
    List<Map<String, Object?>>? habits,
    AuthService? auth,
  }) async {
    final h = SessionHarness(habits: habits, respond: _fake);
    await h.start();
    final links = NfcDeepLinkService(links: () => const Stream.empty());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SessionController>.value(value: h.session),
          ChangeNotifierProvider<AuthService>.value(value: auth ?? h.auth),
          ChangeNotifierProvider<NfcDeepLinkService>.value(value: links),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          navigatorObservers: [routeObserver],
          home: home,
        ),
      ),
    );
    await wait(tester, 2500);
    await shot(tester, name);
    await tester.pumpWidget(const SizedBox.shrink());
    await wait(tester, 300);
    links.dispose();
    h.dispose();
  }

  testWidgets('button screens', (tester) async {
    await show(tester, '01-sign-in', const SignInView());
    await show(
      tester,
      '02-today-empty',
      const DashboardView(),
      habits: const [],
    );
    await show(
      tester,
      '03-today-habits',
      const DashboardView(),
      habits: [
        overviewHabit('h1', 'Morning run'),
        overviewHabit('h2', 'Read 10 pages', versionId: 'v2'),
        overviewHabit('h3', 'Drink water', versionId: 'v3'),
      ],
    );
    await show(tester, '04-add-habit', const CreateHabitView());
    await show(tester, '05-friends', const FriendsView());
    await show(tester, '06-settings', const SettingsView());
    await show(tester, '07-vacations', const VacationListView());
  });
}
