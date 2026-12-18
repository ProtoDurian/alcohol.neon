import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../core/problem.dart';
import '../data/challenge_repository.dart';
import '../features/quests/quest_target.dart';

/// Whether the phone lets LazyTax show alerts.
enum PushPermission { allowed, notAsked, blocked, unavailable }

/// Phone pushes for friend quests through Firebase Cloud Messaging: asks
/// permission, registers this phone's token with zinc's Device API, and
/// hands tapped pushes to the app as a [QuestTarget]. Off (every call a
/// no-op) on landscapes without a `firebase:` config block.
class PushService extends ChangeNotifier {
  PushService._();
  static final PushService instance = PushService._();

  bool _ready = false;
  QuestTarget? _pending;
  String? _registeredFor;
  StreamSubscription<String>? _refresh;
  final _foreground = StreamController<RemoteMessage>.broadcast();

  /// A tapped push waiting for the signed-in shell to open it.
  QuestTarget? get pending => _pending;

  /// Pushes that arrive while the app is open (the system shows none on
  /// Android, and Inbox already updated).
  Stream<RemoteMessage> get foreground => _foreground.stream;

  bool get available => _ready;

  QuestTarget? consume() {
    final t = _pending;
    _pending = null;
    return t;
  }

  /// Starts Firebase for this landscape. Never throws: push is optional and
  /// the Inbox works without it.
  Future<void> init(FirebaseConfig? config) =>
      _starting ??= _start(config);
  Future<void>? _starting;

  Future<void> _start(FirebaseConfig? config) async {
    if (config == null) return;
    try {
      await Firebase.initializeApp(options: firebaseOptions(config));
      final m = FirebaseMessaging.instance;
      // iOS shows a banner while the app is open, like when it's closed.
      await m.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      FirebaseMessaging.onMessage.listen(_foreground.add);
      final initial = await m.getInitialMessage();
      if (initial != null) _open(initial);
      _ready = true;
    } catch (e) {
      debugPrint('Push is off: $e');
    }
  }

  void _open(RemoteMessage message) {
    final data = questData(message.data);
    final target = questTarget(data['kind'] ?? '', data);
    if (target == null) return;
    _pending = target;
    notifyListeners();
  }

  Future<PushPermission> permission() async {
    if (!_ready) return PushPermission.unavailable;
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return _map(s.authorizationStatus);
    } catch (_) {
      return PushPermission.unavailable;
    }
  }

  /// Shows the system prompt (once per install on iOS).
  Future<PushPermission> request() async {
    if (!_ready) return PushPermission.unavailable;
    try {
      final s = await FirebaseMessaging.instance.requestPermission();
      return _map(s.authorizationStatus);
    } catch (_) {
      return PushPermission.unavailable;
    }
  }

  static PushPermission _map(AuthorizationStatus s) => switch (s) {
    AuthorizationStatus.authorized ||
    AuthorizationStatus.provisional => PushPermission.allowed,
    AuthorizationStatus.notDetermined => PushPermission.notAsked,
    AuthorizationStatus.denied ||
    AuthorizationStatus.deniedPermanently => PushPermission.blocked,
  };

  /// Sends this phone's token to zinc for [userId], now and whenever
  /// Firebase rotates it. Call on every launch. Best-effort.
  Future<void> register(String userId, DeviceRepository devices) async {
    await _starting;
    if (!_ready) return;
    final platform = Platform.isIOS ? 'ios' : 'android';
    Future<void> send(String token) async {
      final res = await devices.register(userId, token, platform);
      if (res is Ok) _registeredFor = userId;
    }

    try {
      // zinc's Device API stores FCM registration tokens, not the
      // installation ids the newer register() API reports.
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await send(token);
      await _refresh?.cancel();
      // ignore: deprecated_member_use
      _refresh = FirebaseMessaging.instance.onTokenRefresh.listen(send);
    } catch (e) {
      // iOS has no token until APNs answers (never on a simulator without
      // a push setup); the next launch tries again.
      debugPrint('No push token yet: $e');
    }
  }

  /// On sign-out: deletes this phone's token at Firebase, so no push for the
  /// old account reaches it. Needs no zinc call (the token session is
  /// already over); zinc drops the dead token on its next send.
  Future<void> forget() async {
    await _refresh?.cancel();
    _refresh = null;
    _pending = null;
    if (!_ready || _registeredFor == null) return;
    _registeredFor = null;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }
}

/// The Dart-side Firebase options for this platform.
FirebaseOptions firebaseOptions(FirebaseConfig c) {
  final app = defaultTargetPlatform == TargetPlatform.iOS ? c.ios : c.android;
  return FirebaseOptions(
    apiKey: app.apiKey,
    appId: app.appId,
    messagingSenderId: c.senderId,
    projectId: c.projectId,
    storageBucket: c.storageBucket,
  );
}
