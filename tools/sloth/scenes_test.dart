// ignore_for_file: invalid_use_of_visible_for_testing_member
// Draws every sloth scene of the Flutter app, as tools/sloth/scenes.ts lists them:
// pictures and boxes, as shoot.ts does for Expo. Run by run.sh.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:alcohol_neon/auth/auth_service.dart';
import 'package:alcohol_neon/auth/email_flow.dart';
import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
import 'package:alcohol_neon/config/stakes_feature.dart';
import 'package:alcohol_neon/core/navigation.dart';
import 'package:alcohol_neon/data/charity_repository.dart';
import 'package:alcohol_neon/data/friend_repository.dart';
import 'package:alcohol_neon/features/subscription/billing_widgets.dart'
    as billing;
import 'package:alcohol_neon/features/auth/wisp_hill.dart';
import 'package:alcohol_neon/features/charity/charity_detail_view.dart';
import 'package:alcohol_neon/features/dashboard/dashboard_view.dart';
import 'package:alcohol_neon/features/dashboard/row_hint.dart';
import 'package:alcohol_neon/features/habit/habit_editor_view.dart';
import 'package:alcohol_neon/features/habit/create_habit_view.dart';
import 'package:alcohol_neon/features/habit/stake_sheet.dart';
import 'package:alcohol_neon/features/friends/friend_watcher_sheet.dart';
import 'package:alcohol_neon/features/dashboard/tag_check_in_sheet.dart';
import 'package:alcohol_neon/features/charity/charity_picker.dart';
import 'package:alcohol_neon/features/settings/timezone_picker.dart';
import 'package:alcohol_neon/features/subscription/billing_pages.dart';
import 'package:alcohol_neon/features/subscription/delete_warning.dart';
import 'package:alcohol_neon/features/subscription/keep_habits_view.dart';
import 'package:alcohol_neon/features/subscription/upgrade_sheet.dart';
import 'package:alcohol_neon/widgets/glass_modal.dart';
import 'package:alcohol_neon/features/inbox/inbox_view.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:alcohol_neon/features/nfc/tap_complete_view.dart';
import 'package:alcohol_neon/features/nfc/tag_inspector_view.dart';
import 'package:alcohol_neon/features/dashboard/owed_view.dart';
import 'package:alcohol_neon/features/root/root_view.dart';
import 'package:alcohol_neon/features/settings/settings_view.dart';
import 'package:alcohol_neon/features/dev/wisp_gallery_view.dart';
import 'package:alcohol_neon/features/strava/strava_view.dart';
import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/features/dashboard/today_top.dart';
import 'package:alcohol_neon/features/subscription/change_plan_view.dart';
import 'package:alcohol_neon/features/subscription/plan_hint.dart';
import 'package:alcohol_neon/features/visit/visit_card.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:alcohol_neon/features/subscription/plan_picker_view.dart';
import 'package:alcohol_neon/features/subscription/subscription_controller.dart';
import 'package:alcohol_neon/features/subscription/subscription_view.dart';
import 'package:alcohol_neon/features/vacation/vacation_controller.dart';
import 'package:alcohol_neon/features/vacation/vacation_create_view.dart';
import 'package:alcohol_neon/features/vacation/vacation_list_view.dart';
import 'package:alcohol_neon/features/dev/flight_demo_view.dart';
import 'package:alcohol_neon/services/storefront_service.dart';
import 'package:alcohol_neon/session/session_controller.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/app_loader.dart';
import 'package:alcohol_neon/widgets/wisp.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:puppet/puppet.dart';

import '../../test/support/native_fakes.dart';
import '../../test/support/session_harness.dart';

const ratio = 2.625;
const phone = Size(412, 915);
const frame = Duration(microseconds: 16667);
const email = 'alex@example.com';

/// Files of the app kept in memory: real ones never answer in a test's clock.
final files = <String, String>{};

class _File implements File {
  @override
  final String path;
  _File(this.path);
  @override
  Future<bool> exists() async => files.containsKey(path);
  @override
  bool existsSync() => files.containsKey(path);
  @override
  Future<String> readAsString({Encoding encoding = utf8}) async =>
      files[path] ?? (throw PathNotFoundException(path, const OSError()));
  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async {
    files[path] = contents;
    return this;
  }

  @override
  Future<File> rename(String to) async {
    files[to] = files.remove(path) ?? '';
    return _File(to);
  }

  @override
  Future<File> delete({bool recursive = false}) async {
    files.remove(path);
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

base class _Files extends IOOverrides {
  @override
  File createFile(String path) =>
      path.startsWith('/sloth/') ? _File(path) : super.createFile(path);
}

class _Auth extends HarnessAuth {
  _Auth(super.client, this.page) {
    if (page != 'email' && page != 'username' && page != 'sign-in') return;
    status = AuthStatus.unauthenticated;
  }
  final String page;
  final api = FakeApi();
  late final flow = EmailFlow(
    open: () async => (session: EmailCodeSession(api), error: null),
    done: (_) {},
  );
  @override
  EmailFlow? get emailFlow => page == 'email' ? flow : null;
  @override
  UsernamePrompt? get usernamePrompt => page == 'username'
      ? UsernamePrompt(
          draft: '',
          save: (_) => Completer<Never>().future,
          keepDraft: (_) {},
          cancel: () {},
          anotherEmail: ({bool hint = false}) {},
        )
      : null;
}

class _Storefront implements StorefrontService {
  @override
  Future<StorefrontInfo> resolve() async =>
      const StorefrontInfo(platform: 'android', countryCode: 'SG');
}

void main() {
  final scenes =
      (jsonDecode(
                File(Platform.environment['SLOTH_SCENES']!).readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();
  final out = Platform.environment['SLOTH_OUT']!;
  final only = Platform.environment['SLOTH_ONLY'] ?? 'all';
  final looks = (Platform.environment['SLOTH_LOOKS'] ?? 'light,dark').split(
    ',',
  );
  bool wanted(String name) =>
      only == 'all' ||
      only
          .split(',')
          .any(
            (n) => n.endsWith('*')
                ? name.startsWith(n.substring(0, n.length - 1))
                : n == name,
          );

  setUpAll(() async {
    IOOverrides.global = _Files();
    StakesFeature.instance.answer(true);
    await loadHarnessConfig();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '/sloth',
        );
    // A shop with nothing to sell.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('purchases_flutter'),
          (_) async => throw PlatformException(code: 'no shop'),
        );
    final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json'));
    for (final family in fonts as List) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold', 'Black']) {
      final file = File('${Platform.environment['ROBOTO']}/Roboto-$weight.ttf');
      roboto.addFont(file.readAsBytes().then(ByteData.sublistView));
    }
    await roboto.load();
  });

  for (final scene in scenes) {
    if (!wanted(scene['name'] as String)) continue;
    for (final look in looks) {
      testWidgets('${scene['name']} $look', (tester) async {
        await _Scene(
          tester,
          scene,
          look == 'dark',
        ).play('$out/${scene['name']}-$look');
      });
    }
  }
}

class _Scene {
  final WidgetTester tester;
  final Map<String, dynamic> scene;
  final bool dark;
  _Scene(this.tester, this.scene, this.dark);

  late final Map<String, dynamic> answers = {
    ...scene['data'] as Map<String, dynamic>,
  };
  bool holding = false;
  late final _Auth auth;
  late final SubscriptionController plans;
  final _picture = GlobalKey();

  Future<http.Response?> respond(http.Request request) {
    final path = request.url.path.split('/api/v1.0/').last;
    if (request.method == 'POST' && path.endsWith('/executions')) {
      answers.addAll((answers['then'] as Map<String, dynamic>?) ?? {});
    }
    final body = answers[path];
    if ((holding || body == null) && (scene['waits'] as List).contains(path)) {
      return Completer<Never>().future;
    }
    if ((scene['lost'] as List).contains(path)) {
      return Future.error(http.ClientException('No network'));
    }
    return Future.value(
      body == null
          ? jsonResponse({'title': 'Not found', 'status': 404}, 404)
          : jsonResponse(body as Object),
    );
  }

  Future<void> play(String folder) async {
    final page = scene['page'] as String;
    if (const [
      'tag-inspector',
      'tag-check-in',
      'new-habit',
      'edit-habit',
    ].contains(page)) {
      const channel = MethodChannel('plugins.flutter.io/nfc_manager');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'Nfc#isAvailable' ? true : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    // No plugin answers in a test, and then the page takes UTC at once. This
    // scene waits for the phone to tell its timezone, once the app has started.
    if ((scene['waits'] as List).contains('the timezone of the phone')) {
      const channel = MethodChannel('flutter_timezone');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (_) => holding
            ? Completer<Object?>().future
            : throw MissingPluginException(),
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    final view = tester.view;
    view.devicePixelRatio = ratio;
    view.physicalSize = phone * ratio;
    view.padding = view.viewPadding = const FakeViewPadding(
      top: 40 * ratio,
      bottom: 24 * ratio,
    );
    tester.platformDispatcher.platformBrightnessTestValue = dark
        ? Brightness.dark
        : Brightness.light;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: scene['reduce'] as bool);
    addTearDown(view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    AppLoader.loops = true;
    final semantics = tester.ensureSemantics();
    debugDisableShadows = false;
    _visits();
    // The app remembers these for as long as it runs; each scene is a new run.
    VisitLanding.resetPlayed();
    PlanHint.reset();

    final h = SessionHarness(respond: respond);
    auth = _Auth(h.client, page);
    final session = SessionController(
      auth,
      timezonePreference: h.timezonePreference,
      cache: h.cache,
    );
    RowHint.instance.load().ignore();
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    await tester.runAsync(() async {
      await Future.wait(WispPose.values.map(Wisp.preload));
      for (final file in _pictures) {
        if (context.mounted) await precacheImage(AssetImage(file), context);
      }
    });
    final signedIn = auth.status == AuthStatus.authenticated;
    if (signedIn && page != 'launch') {
      unawaited(session.bootstrap());
      await _rest();
      expect(session.phase, SessionPhase.ready);
    }
    holding = true;
    final home = await _page(page, session);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthService>.value(value: auth),
          ChangeNotifierProvider<SessionController>.value(value: session),
          ChangeNotifierProvider(create: (_) => NfcDeepLinkService()),
        ],
        child: RepaintBoundary(
          key: _picture,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            navigatorObservers: [routeObserver],
            theme: AppTheme.lightFor(AppColour.sky),
            darkTheme: AppTheme.darkFor(AppColour.sky),
            builder: (_, child) => StakesScope(child: child!),
            // A page opened from another one, so it has its way back.
            onGenerateInitialRoutes: (_) => [
              if (!const ['today', 'friends', 'me'].contains(page) &&
                  signedIn &&
                  page != 'launch')
                MaterialPageRoute<void>(builder: (_) => const SizedBox()),
              MaterialPageRoute<void>(builder: (_) => home),
            ],
            onGenerateRoute: (_) => null,
          ),
        ),
      ),
    );
    await _rest();
    final sheet = const [
      'tag-check-in',
      'stake',
      'friend-watchers',
      'upgrade',
    ].contains(page);
    if (sheet) {
      final context = tester.element(find.byType(DashboardView));
      if (page == 'stake') {
        unawaited(showStakeSheet(context));
      } else if (page == 'friend-watchers') {
        unawaited(
          pickFriendWatchers(
            context,
            load: () =>
                FriendRepository(auth.makeApiClient()).friends('user-1'),
            initial: const {},
          ),
        );
      } else {
        unawaited(
          showGlassSheet<void>(
            context,
            (_) => switch (page) {
              'tag-check-in' => const TagCheckInSheet(name: 'Read a chapter'),
              _ => UpgradeSheet(
                controller: plans,
                limit: PlanLimit.habits,
                title: 'You have 5 habits',
                message: 'That is the most on Free.',
              ),
            },
          ),
        );
      }
      await _rest();
    }
    if (page == 'friends' || page == 'me') {
      await tester.tap(find.text(page == 'me' ? 'Me' : 'Friends').last);
      await _rest();
    }

    await tester.runAsync(() => Directory(folder).create(recursive: true));
    final boxes = <String, dynamic>{};
    final words = <String, dynamic>{};
    final acts = [...(scene['do'] as List).cast<Map<String, dynamic>>()];
    var frames = 0;
    double at() => frames * 1000 / 60;
    for (final time in (scene['times'] as List).cast<int>()) {
      for (;;) {
        while (acts.isNotEmpty && (acts.first['at'] as int) <= at() + .5) {
          await _act(acts.removeAt(0));
          await _rest();
        }
        if (at() >= time - .5) break;
        await tester.pump(frame);
        frames++;
      }
      boxes['$time'] = _boxes();
      if (Platform.environment['SLOTH_WORDS'] == '1') {
        words['$time'] = _words();
      }
      await _shoot('$folder/$time.png');
    }
    await tester.runAsync(
      () => File(
        '$folder/boxes.json',
      ).writeAsString(const JsonEncoder.withIndent(' ').convert(boxes)),
    );
    semantics.dispose();
    if (words.isNotEmpty) {
      await tester.runAsync(
        () => File('$folder/words.json').writeAsString(jsonEncode(words)),
      );
    }
    debugDisableShadows = true;
    // Answers that never come give up while their page still stands.
    await tester.pump(const Duration(seconds: 30));
    await _rest();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    tester.takeException();
    session.dispose();
  }

  /// The answers and pictures that came back "at once", without moving the clock.
  Future<void> _rest() async {
    for (var i = 0; i < 12; i++) {
      if (i % 4 == 3) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
      }
      await tester.pump();
    }
  }

  void _visits() {
    files.clear();
    final now = DateTime.now();
    String day(int back) =>
        DateTime(now.year, now.month, now.day - back).toIso8601String();
    final back = scene['visits'] == 'today' ? 0 : 1;
    files['/sloth/row_hint.json'] = '{"seen":true}';
    if (scene['visits'] == 'none') return;
    files['/sloth/visits.json'] = jsonEncode({
      'userId': 'user-1',
      'lastOpen': day(back).substring(0, 10),
      'best': 52,
      'dates': [for (var i = back; i < 40; i++) day(i).substring(0, 10)],
      'queue': <String>[],
      'vacations': <Object>[],
    });
  }

  Future<Widget> _page(String page, SessionController session) async {
    plans = SubscriptionController(
      repository: session.subscriptions,
      storefront: _Storefront(),
      userId: 'user-1',
      launcher: (_) async => true,
      ios: false,
    );
    if (const [
          'plan-picker',
          'change-plan',
          'web-plans',
          'keep-habits',
          'delete-warning',
          'billing-success',
          'checking-purchase',
          'status-check',
          'other-account',
          'restore',
          'upgrade',
        ].contains(page) ||
        page.startsWith('pay-') ||
        (scene['do'] as List).any((a) => a['act'] == 'keep-notice')) {
      unawaited(plans.load());
      for (var i = 0; i < 12; i++) {
        await tester.pump();
      }
    }
    final pro = scene['tier'] == 'pro';
    return switch (page) {
      'today' ||
      'friends' ||
      'me' ||
      'stake' ||
      'friend-watchers' ||
      'tag-check-in' ||
      'upgrade' => const DashboardView(),
      'timezone' => const TimezonePicker(
        timezones: ['Asia/Singapore', 'Asia/Tokyo', 'Europe/London'],
      ),
      'new-habit' => const CreateHabitView(),
      'charity-picker' => CharityPicker(
        repository: session.charities,
        causeRepository: session.causes,
      ),
      'charity-finder' => CharityBrowse(
        repository: session.charities,
        causeRepository: session.causes,
        selectionMode: false,
      ),
      'strava-consent' => const StravaConsentView(),
      'web-plans' => WebPlansView(controller: plans),
      'keep-habits' => KeepHabitsView(controller: plans),
      'delete-warning' => DeleteWarningView(controller: plans),
      'billing-success' => SuccessPage(controller: plans, tier: 'pro'),
      'checking-purchase' => CheckingPurchasePage(controller: plans),
      'other-account' => OtherAccountPage(controller: plans),
      'restore' => RestorePage(controller: plans),
      'status-check' => StatusCheckPage(
        controller: plans,
        wisp: billing.WispPose.nap,
        title: 'Payment pending',
        body:
            'Follow the steps in Google Play to finish. You keep Free until then.',
        secondLabel: 'Done',
      ),
      'demo-flight' => const FlightDemoView(landing: false),
      'demo-landing' => const FlightDemoView(landing: true),
      'subscription' => const SubscriptionView(),
      'plan-picker' => PlanPickerView(controller: plans),
      'change-plan' => ChangePlanView(
        controller: plans,
        from: plans.plans[pro ? 1 : 2],
        to: plans.plans[pro ? 2 : 1],
      ),
      'inbox' => const InboxView(),
      'vacations' => const VacationListView(),
      'new-vacation' => ChangeNotifierProvider(
        create: (_) => VacationController(session)..load(),
        child: const VacationCreateView(),
      ),
      'charity' => CharityDetailView(
        repository: CharityRepository(auth.makeApiClient()),
        charityId: 'ch1',
      ),
      'strava' => const StravaView(),
      'owed' => const OwedView(),
      'edit-habit' => const HabitEditorView(habitId: 'h1'),
      'settings' => const SettingsView(),
      'tap-complete' => const TapCompleteView(tagId: 'abc123'),
      'tag-inspector' => const TagInspectorView(),
      'gallery' => const WispGalleryView(),
      _ when page.startsWith('pay-') => _Paid(plans, page.substring(4)),
      _ => const RootView(),
    };
  }

  Future<void> _act(Map<String, dynamic> step) async {
    switch (step['act'] as String) {
      case 'blur':
        FocusManager.instance.primaryFocus?.unfocus();
      case 'keyboard':
        tester.view.viewInsets = const FakeViewPadding(bottom: 300 * ratio);
        tester.view.padding = const FakeViewPadding(top: 40 * ratio);
      case 'bad-email':
        auth.flow.setEmail('alex');
        unawaited(auth.flow.sendCode());
      case 'send-code':
        auth.flow.setEmail(email);
        unawaited(auth.flow.sendCode());
      case 'wrong-code':
        auth.api.checkErrors.add(
          const LogtoApiException(400, 'verification_code.code_mismatch'),
        );
        unawaited(auth.flow.check('123456'));
      case 'right-code':
        auth.api.checkGate = Completer<void>();
        unawaited(auth.flow.check('123456'));
      case 'signed-in':
        auth.api.checkGate!.complete();
      case 'open-day':
        await tester.tap(
          find.bySemanticsLabel(RegExp('habits left today')).first,
        );
      case 'open-visit':
        await tester.tap(
          find.bySemanticsLabel(RegExp('Visit streak, day')).first,
        );
      case 'tick':
        await tester.tap(find.bySemanticsLabel(RegExp('Check in Read')).first);
      case 'close':
        await tester.tapAt(const Offset(200, 20));
      case 'open-error':
        unawaited(
          showErrorSheet(
            tester.element(find.byType(TodayTop)),
            const Problem(
              type: 'about:blank',
              title: 'Service unavailable',
              status: 503,
            ),
            screen: 'profile',
            doing: 'delete your account',
            thing: 'account',
            onRetry: () {},
          ),
        );
      case 'open-upgrade':
        unawaited(
          showUpgradeSheet(
            tester.element(find.byType(TodayTop)),
            limit: PlanLimit.habits,
            title: 'You have 5 habits',
            message: 'That is the most on Free.',
            note: 'Your new habit is saved. Come back to it any time.',
          ),
        );
      case 'keep-notice':
        unawaited(
          showKeepHabitsNotice(tester.element(find.byType(TodayTop)), plans),
        );
      case 'type-habit':
        await tester.enterText(
          find.byType(EditableText).first,
          step['to'] as String,
        );
      case 'tap':
        final label = step['to'] as String;
        if (label == 'Complete with Strava') {
          await tester.scrollUntilVisible(
            find.text(label),
            250,
            scrollable: find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tester.pump();
        }
        await tester.tap(
          label == 'Find your email'
              ? find.text('Joined with Apple? Find your email')
              : find.text(label).first,
        );
    }
  }

  Future<void> _shoot(String file) async {
    final box =
        _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File(file).writeAsBytes(data!.buffer.asUint8List());
    });
  }

  List<Map<String, Object?>> _words() {
    final list = <Map<String, Object?>>[];
    void visit(Element e) {
      if (e.widget is RichText && e.renderObject is RenderParagraph) {
        final paragraph = e.renderObject! as RenderParagraph;
        final text = paragraph.text.toPlainText();
        final box = _box(e);
        if (text.trim().isNotEmpty && box['opacity'] != 0) {
          final lines = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length),
          );
          list.add({
            'text': text,
            ...box,
            'lines': lines.map((line) => line.top.round()).toSet().length,
            'color': paragraph.text.style?.color?.toARGB32().toRadixString(16),
          });
        }
      }
      e.visitChildren(visit);
    }

    _picture.currentContext!.visitChildElements(visit);
    return list;
  }

  /// The box of every sloth and butterfly, and what the sloth plays.
  List<Map<String, Object?>> _boxes() {
    final list = <Map<String, Object?>>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is PuppetView) {
        final state = (e as StatefulElement).state as dynamic;
        final pose = WispPose.values.firstWhere((p) => _is(p, w));
        final now = state.current as Pose;
        list.add({
          'kind': 'wisp',
          'pose': pose.name,
          'clip': w.clip,
          ..._box(e),
          'time': _time(w, now),
          'controls': {...now},
        });
      } else if (w is WispHill && !w.hidden) {
        // The hill draws its own puppets: where they rest, from its numbers.
        final box = _box(e);
        final k = w.width / 860, left = 70 * (box['w']! as double) / 402;
        final sitting = w.width * 1.05;
        final crawls = {
          'x': left - 85 * k,
          'y': w.crest + WispHill.sink - 448 * k,
          'w': w.width,
          'h': 540 * k,
        };
        list.add({
          'kind': 'wisp',
          'pose': w.cheer ? 'sitting' : 'crawling',
          'clip': w.cheer ? 'cheer' : 'rest',
          'opacity': .94,
          ...w.cheer
              ? {
                  'x': left - 85 * k + 300 * k - .22 * sitting,
                  'y': w.crest + WispHill.sink - .925 * sitting,
                  'w': sitting,
                  'h': sitting,
                }
              : crawls,
        });
      } else if (w is WispBranch) {
        list.add({'kind': 'branch', ..._box(e)});
      } else if (w is RawImage && w.image != null) {
        String? name;
        e.visitAncestorElements((a) {
          final image = a.widget;
          if (image is Image && image.image is AssetImage) {
            final asset = (image.image as AssetImage).assetName;
            name = asset.contains('brand/wisp/')
                ? asset.split('brand/').last
                : asset.split('/').last;
          }
          return name == null && image is! Image;
        });
        final file = name?.replaceAll('.webp', '');
        if (file != null && RegExp('wisp|butterfly|wing|hold').hasMatch(file)) {
          list.add({'kind': file, ..._box(e)});
        }
      }
      e.visitChildren(visit);
    }

    _picture.currentContext!.visitChildElements(visit);
    return list;
  }

  bool _is(WispPose pose, PuppetView w) => switch (pose) {
    WispPose.sitting => w.data.clips.containsKey('dream'),
    WispPose.crawling => w.data.clips.containsKey('rest'),
    WispPose.hanging => w.data.clips.containsKey('climb'),
  };

  Map<String, Object?> _box(Element e) {
    final box = e.renderObject! as RenderBox;
    final r = MatrixUtils.transformRect(
      box.getTransformTo(_picture.currentContext!.findRenderObject()),
      Offset.zero & box.size,
    );
    var opacity = 1.0;
    for (RenderObject? at = box; at != null; at = at.parent) {
      if (at is RenderOpacity) opacity *= at.opacity;
      if (at is RenderAnimatedOpacityMixin) opacity *= at.opacity.value;
      if (at is RenderSliverOpacity) opacity *= at.opacity;
      if (at is RenderOffstage && at.offstage) opacity = 0;
    }
    return {
      'x': r.left,
      'y': r.top,
      'w': r.width,
      'h': r.height,
      'opacity': (opacity * 100).round() / 100,
    };
  }

  /// Where in its clip a puppet is: the moment whose pose is nearest.
  double _time(PuppetView w, Pose now) {
    final puppet = Puppet(w.data);
    var best = double.infinity, at = 0.0;
    final long = w.data.clips[w.clip!]!.duration;
    for (var t = 0.0; t < long; t += 1 / 120) {
      var off = 0.0;
      puppet.sample(w.clip!, t).forEach((k, v) {
        off += math.pow(v - (now[k] ?? 0), 2);
      });
      if (off < best) {
        best = off;
        at = t;
      }
    }
    return at;
  }
}

/// How a payment ended: the app's own pages, opened as it opens them.
class _Paid extends StatefulWidget {
  final SubscriptionController plans;
  final String end;
  const _Paid(this.plans, this.end);
  @override
  State<_Paid> createState() => _PaidState();
}

class _PaidState extends State<_Paid> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showBillingEnd(
        context,
        widget.plans,
        switch (widget.end) {
          'checking' => BillingEnd.checking,
          'done' => BillingEnd.confirmed,
          'waiting' => BillingEnd.pending,
          'browser' => BillingEnd.webOpened,
          'unsure' => BillingEnd.unsure,
          'other' => BillingEnd.otherAccount,
          _ => BillingEnd.failed,
        },
        tier: 'pro',
        retry: () async => BillingEnd.failed,
      );
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

final _pictures = [
  for (final pose in const [
    'cheer',
    'hello',
    'nap',
    'puzzled',
    'search',
    'sit',
    'wave',
  ]) ...['assets/brand/wisp/$pose.webp', 'assets/brand/wisp/face/$pose.webp'],
  'assets/brand/wisp0.webp',
  'assets/brand/wisp1.webp',
  'assets/brand/grain.png',
  'assets/brand/gaegu0.png',
  'assets/brand/gaegu1.png',
  'assets/brand/visit_butterfly.webp',
  'assets/brand/butterfly_open.webp',
  'assets/brand/wisp_loader_body.webp',
  'assets/brand/wisp_loader_butterfly.webp',
];
