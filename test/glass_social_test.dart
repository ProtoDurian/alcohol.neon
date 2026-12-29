import 'dart:convert';

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/features/friends/friends_view.dart';
import 'package:alcohol_neon/features/inbox/inbox_view.dart';
import 'package:alcohol_neon/features/strava/strava_activities.dart';
import 'package:alcohol_neon/features/strava/strava_view.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/glass_list.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'support/session_harness.dart';

const platforms = [TargetPlatform.iOS, TargetPlatform.android];

Future<void> pump(
  WidgetTester tester,
  SessionHarness h,
  Widget home, {
  required TargetPlatform platform,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionController>.value(value: h.session),
        ChangeNotifierProvider<AuthService>.value(value: h.auth),
      ],
      child: MaterialApp(
        theme: AppTheme.light.copyWith(platform: platform),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    h.dispose();
  });
}

Iterable<http.Request> calls(SessionHarness h, String method, String path) =>
    h.requests.where((r) => r.method == method && r.url.path.endsWith(path));

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const timezoneChannel = MethodChannel('flutter_timezone');
  const linkMethods = MethodChannel('com.llfbandit.app_links/messages');
  const linkEvents = MethodChannel('com.llfbandit.app_links/events');

  setUpAll(loadHarnessConfig);
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'LazyTax',
      packageName: 'cloud.durian.pichu.alcohol.neon.app',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
    messenger.setMockMethodCallHandler(timezoneChannel, (_) async {
      throw PlatformException(code: 'unavailable');
    });
    messenger.setMockMethodCallHandler(linkMethods, (_) async => null);
    messenger.setMockMethodCallHandler(linkEvents, (_) async => null);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(timezoneChannel, null);
    messenger.setMockMethodCallHandler(linkMethods, null);
    messenger.setMockMethodCallHandler(linkEvents, null);
  });

  group('Friends', () {
    Future<http.Response?> friends(http.Request r) async {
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
          'outgoing': [
            {'requestId': 'r-jonas', 'userId': 'u-jonas', 'username': 'jonas'},
          ],
        });
      }
      if (path.endsWith('/Friend/user-1/search')) {
        return jsonResponse([
          {'userId': 'u-aria', 'username': 'aria', 'relation': 'none'},
          {'userId': 'u-arjun', 'username': 'arjun', 'relation': 'friend'},
        ]);
      }
      if (r.method == 'DELETE' || r.method == 'POST') {
        return jsonResponse({'relation': 'outgoing'});
      }
      return null;
    }

    testWidgets('requests come before the invite, and search shows only '
        'results, each with its one action', (tester) async {
      final h = SessionHarness(respond: friends);
      await h.start();
      await pump(tester, h, const FriendsView(), platform: TargetPlatform.iOS);

      final requests = tester.getTopLeft(find.text('Requests')).dy;
      final invite = tester.getTopLeft(find.text('Invite a friend')).dy;
      expect(requests, lessThan(invite));
      expect(find.widgetWithText(GlassButton, 'Accept'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Requests'), findsNothing);
      expect(find.text('Invite a friend'), findsNothing);
      expect(find.text('People'), findsOneWidget);
      // A friend has nothing to do; a stranger has Add.
      expect(find.widgetWithText(GlassButton, 'Add'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Add'));
      await tester.pumpAndSettle();
      final sent =
          jsonDecode(calls(h, 'POST', '/Friend/user-1/requests').single.body)
              as Map;
      expect(sent['toUserId'], 'u-aria');
    });

    testWidgets('Accept, Decline and Cancel resolve the request by its ID, '
        'and one already resolved just reloads', (tester) async {
      final h = SessionHarness(
        respond: (r) async {
          // priya cancelled before we declined: zinc says it's resolved.
          if (r.url.path.endsWith('/requests/r-priya/resolve') &&
              jsonDecode(r.body)['decision'] == 'decline') {
            return jsonResponse({
              'type':
                  'https://zinc.test/docs/pichu/alcohol/zinc/api/v1/friend_request_resolved',
              'title': 'Friend Request Resolved',
              'status': 409,
              'detail': 'This friend request has already been resolved.',
            }, 409);
          }
          if (r.url.path.endsWith('/resolve')) {
            return jsonResponse({'status': 'resolved'});
          }
          return friends(r);
        },
      );
      await h.start();
      await pump(tester, h, const FriendsView(), platform: TargetPlatform.iOS);
      List<String> decisions(String requestId) => [
        for (final r in calls(
          h,
          'POST',
          '/Friend/user-1/requests/$requestId/resolve',
        ))
          jsonDecode(r.body)['decision'] as String,
      ];
      int reloads() => calls(h, 'GET', '/Friend/user-1/requests').length;

      final before = reloads();
      await tester.tap(find.widgetWithText(GlassButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(decisions('r-priya'), ['decline']);
      expect(find.textContaining('already been resolved'), findsNothing);
      expect(reloads(), before + 1);

      final cancel = find.widgetWithText(GlassButton, 'Cancel');
      await tester.scrollUntilVisible(
        cancel,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(cancel);
      await tester.pumpAndSettle();
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(decisions('r-jonas'), ['cancel']);

      final accept = find.widgetWithText(GlassButton, 'Accept');
      await tester.scrollUntilVisible(
        accept,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(accept);
      await tester.pumpAndSettle();
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(decisions('r-priya'), ['decline', 'accept']);
    });

    for (final platform in platforms) {
      final ios = platform == TargetPlatform.iOS;
      testWidgets('${platform.name}: removing a friend goes through the more '
          'button${ios ? '' : ' menu'} and asks first', (tester) async {
        final h = SessionHarness(respond: friends);
        await h.start();
        await pump(tester, h, const FriendsView(), platform: platform);

        expect(find.byTooltip('Remove friend'), findsNothing);
        await tester.scrollUntilVisible(
          find.byTooltip('More for sam'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('More for sam'));
        await tester.pumpAndSettle();
        if (!ios) {
          await tester.tap(find.text('Remove friend'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Remove sam?'), findsOneWidget);
        expect(calls(h, 'DELETE', '/u-sam'), isEmpty);
        await tester.tap(
          ios
              ? find.widgetWithText(CupertinoActionSheetAction, 'Remove friend')
              : find.widgetWithText(TextButton, 'Remove friend'),
        );
        await tester.pumpAndSettle();
        expect(calls(h, 'DELETE', '/Friend/user-1/u-sam'), hasLength(1));
      });
    }

    testWidgets('an invite code is entered in a sheet, not a dialog', (
      tester,
    ) async {
      final h = SessionHarness(respond: friends);
      await h.start();
      await pump(
        tester,
        h,
        const FriendsView(),
        platform: TargetPlatform.android,
      );
      await tester.tap(find.text('Have a code? Enter it'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Enter an invite'), findsOneWidget);
    });
  });

  group('Inbox', () {
    final now = DateTime.now().toUtc();
    Future<http.Response?> inbox(http.Request r) async {
      final path = r.url.path;
      if (r.method == 'GET' && path.endsWith('/Inbox/user-1')) {
        return jsonResponse([
          {
            'id': 'n1',
            'kind': 'friend_request',
            'title': 'priya wants to be friends',
            'body': '',
            'data': jsonEncode({
              'requestId': 'r-priya',
              'fromUserId': 'u-priya',
            }),
            'createdAtUtc': now.toIso8601String(),
          },
          {
            'id': 'n2',
            'kind': 'friend_accepted',
            'title': 'sam accepted your request',
            'body': '',
            'createdAtUtc': now
                .subtract(const Duration(days: 3))
                .toIso8601String(),
            'readAtUtc': now.toIso8601String(),
          },
        ]);
      }
      if (path.endsWith('/read-all')) return jsonResponse(1);
      if (path.endsWith('/resolve')) {
        return jsonResponse({'requestId': 'r-priya', 'status': 'accepted'});
      }
      if (r.method == 'POST') return http.Response('', 204);
      return null;
    }

    testWidgets('groups by day, answers requests in place, and marks all '
        'read from the bar', (tester) async {
      final h = SessionHarness(respond: inbox);
      await h.start();
      await pump(tester, h, const InboxView(), platform: TargetPlatform.iOS);

      final today = tester.getTopLeft(find.text('Today')).dy;
      final earlier = tester.getTopLeft(find.text('Earlier')).dy;
      final request = tester
          .getTopLeft(find.text('priya wants to be friends'))
          .dy;
      final accepted = tester
          .getTopLeft(find.text('sam accepted your request'))
          .dy;
      expect(today, lessThan(request));
      expect(request, lessThan(earlier));
      expect(earlier, lessThan(accepted));

      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(calls(h, 'POST', '/Inbox/user-1/read-all'), hasLength(1));
      await tester.tap(find.widgetWithText(GlassButton, 'Accept'));
      await tester.pumpAndSettle();
      final resolved = calls(
        h,
        'POST',
        '/Friend/user-1/requests/r-priya/resolve',
      ).single;
      expect(jsonDecode(resolved.body), {'decision': 'accept'});
      expect(find.text('You’re now friends'), findsOneWidget);
    });
  });

  testWidgets('FreezeNotice_RendersServerBodyWithoutActorAction', (
    tester,
  ) async {
    final h = SessionHarness(
      respond: (r) async {
        if (r.method == 'GET' && r.url.path.endsWith('/Inbox/user-1')) {
          return jsonResponse([
            {
              'id': 'n1',
              'kind': 'freeze_policy',
              'title': 'Your freeze balance is ready',
              'body': 'You have 3 of 3 freezes.',
              'data': jsonEncode({'balance': 3, 'cap': 3}),
              'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
            },
            {
              'id': 'n2',
              'kind': 'some_future_kind',
              'title': 'Something new',
              'body': 'Still shown.',
              'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
            },
          ]);
        }
        return null;
      },
    );
    await h.start();
    await pump(tester, h, const InboxView(), platform: TargetPlatform.iOS);
    expect(find.text('Your freeze balance is ready'), findsOneWidget);
    expect(find.text('You have 3 of 3 freezes.'), findsOneWidget);
    expect(find.byIcon(Icons.ac_unit_rounded), findsOneWidget);
    expect(find.text('Something new'), findsOneWidget);
    expect(find.text('Still shown.'), findsOneWidget);
    expect(find.widgetWithText(GlassButton, 'Accept'), findsNothing);
  });

  testWidgets('StravaDone_ShowsTheSportPicture_AndTapOpensToday', (
    tester,
  ) async {
    final h = SessionHarness(
      respond: (r) async {
        if (r.method == 'GET' && r.url.path.endsWith('/Inbox/user-1')) {
          final now = DateTime.now().toUtc().toIso8601String();
          return jsonResponse([
            {
              'id': 'n1',
              'kind': 'strava_done',
              'title': 'Congrats! Morning run is done\u00A0🎉',
              'body':
                  'Your 5.2 km run on Strava counted. Great job, keep it up.',
              'data': jsonEncode({
                'habitId': 'h1',
                'localDate': '2026-12-23',
                'activityId': 555,
                'sportType': 'Run',
              }),
              'createdAtUtc': now,
            },
            {
              'id': 'n2',
              'kind': 'strava_done',
              'title': 'Evening ride is open again',
              'body': 'Its Strava activity no longer counts for it.',
              'data': jsonEncode({'habitId': 'h2', 'localDate': '2026-12-23'}),
              'createdAtUtc': now,
            },
          ]);
        }
        if (r.method == 'POST') return http.Response('', 204);
        return null;
      },
    );
    await h.start();
    // Today underneath, the Inbox on top, as from the bell.
    await pump(
      tester,
      h,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const InboxView())),
              child: const Text('Today home'),
            ),
          ),
        ),
      ),
      platform: TargetPlatform.iOS,
    );
    await tester.tap(find.text('Today home'));
    await tester.pumpAndSettle();

    // The run's own picture, and the plain sports tile for a row with no
    // sport; never the bell.
    expect(
      find.byWidgetPredicate((w) => w is ActivityArt && w.sportType == 'Run'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) => w is ActivityArt && w.sportType == ''),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.notifications_rounded), findsNothing);

    await tester.tap(find.textContaining('Morning run is done'));
    await tester.pumpAndSettle();
    expect(find.byType(InboxView), findsNothing);
    expect(find.text('Today home'), findsOneWidget);
    expect(calls(h, 'POST', '/Inbox/user-1/n1/read'), hasLength(1));
  });

  group('Strava', () {
    Future<http.Response?> connected(http.Request r) async {
      final path = r.url.path;
      if (path.endsWith('/Strava/user-1')) {
        return r.method == 'DELETE'
            ? http.Response('', 204)
            : jsonResponse({
                'connected': true,
                'connectedAtUtc': '2026-11-04T08:00:00Z',
              });
      }
      if (path.endsWith('/Subscription/user-1')) {
        return jsonResponse({'tier': 'pro'});
      }
      return null;
    }

    for (final platform in platforms) {
      final ios = platform == TargetPlatform.iOS;
      testWidgets('${platform.name}: Disconnect is a red row that asks with '
          '${ios ? 'an action sheet' : 'a dialog'}', (tester) async {
        final h = SessionHarness(respond: connected);
        await h.start();
        await pump(tester, h, const StravaView(), platform: platform);

        expect(find.text('Habits check themselves off'), findsOneWidget);
        expect(find.byType(OutlinedButton), findsNothing);
        await tester.tap(find.text('Disconnect Strava'));
        await tester.pumpAndSettle();
        expect(
          find.byType(ios ? CupertinoActionSheet : AlertDialog),
          findsOneWidget,
        );
        expect(calls(h, 'DELETE', '/Strava/user-1'), isEmpty);
        await tester.tap(
          ios
              ? find.widgetWithText(CupertinoActionSheetAction, 'Disconnect')
              : find.widgetWithText(TextButton, 'Disconnect'),
        );
        await tester.pumpAndSettle();
        expect(calls(h, 'DELETE', '/Strava/user-1'), hasLength(1));
      });
    }

    testWidgets('the consent screen keeps Connect in the bottom bar', (
      tester,
    ) async {
      final h = SessionHarness();
      await h.start();
      await pump(
        tester,
        h,
        const StravaConsentView(),
        platform: TargetPlatform.iOS,
      );
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.bottomNavigationBar, isNotNull);
      expect(
        find.descendant(
          of: find.byWidget(scaffold.bottomNavigationBar!),
          matching: find.byType(ConnectWithStravaButton),
        ),
        findsOneWidget,
      );
    });
  });
}
