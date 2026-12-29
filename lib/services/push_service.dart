import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../core/problem.dart';
import '../data/device_repository.dart';
import 'notification_service.dart';

/// Phone pushes through Firebase Cloud Messaging: registers this phone's
/// token with zinc's Device API and opens Today when a push is tapped. Off
/// (every call a no-op) on landscapes without a `firebase:` config block.
/// Notification permission is the one habit reminders already ask for.
class PushService extends ChangeNotifier {
  PushService._();
  static final PushService instance = PushService._();

  bool _ready = false;
  bool _openToday = false;
  String? _openQuest;
  String? _registeredFor;
  StreamSubscription<String>? _refresh;

  /// A tapped push asks for Today; the signed-in shell takes it.
  bool takeOpenToday() {
    final open = _openToday;
    _openToday = false;
    return open;
  }

  /// A tapped quest push asks for its quest; the signed-in shell takes it.
  String? takeOpenQuest() {
    final id = _openQuest;
    _openQuest = null;
    return id;
  }

  /// Starts Firebase for this landscape. Never throws: push is optional and
  /// the Inbox works without it.
  Future<void> init(FirebaseConfig? config) => _starting ??= _start(config);
  Future<void>? _starting;

  Future<void> _start(FirebaseConfig? config) async {
    if (config == null) return;
    try {
      await Firebase.initializeApp(options: firebaseOptions(config));
      FirebaseMessaging.onBackgroundMessage(pushInBackground);
      final m = FirebaseMessaging.instance;
      // iOS shows a banner while the app is open, like when it's closed.
      await m.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      FirebaseMessaging.onMessage.listen(_arrived);
      final initial = await m.getInitialMessage();
      if (initial != null) _open(initial);
      _ready = true;
    } catch (e) {
      debugPrint('Push is off: $e');
    }
  }

  /// Counts pushes that arrived while the app was open. Each one means zinc
  /// changed something (a Strava done tick, a quest, a new Inbox item), so
  /// Today and the Inbox badge re-read when it changes.
  final ValueNotifier<int> arrivals = ValueNotifier(0);

  Future<void> _arrived(RemoteMessage message) async {
    arrivals.value++;
    await dropSettledReminder(message);
  }

  void _open(RemoteMessage message) {
    // Quest pushes carry their quest; the rest (a Strava cheer) open Today.
    final quest = message.data['challengeId'];
    if (quest is String && quest.isNotEmpty) {
      _openQuest = quest;
    } else {
      _openToday = true;
    }
    notifyListeners();
  }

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
      // iOS has no token until APNs answers; the next launch tries again.
      debugPrint('No push token yet: $e');
    }
  }

  /// On sign-out: deletes this phone's token at Firebase, so no push for the
  /// old account reaches it. zinc drops the dead token on its next send.
  Future<void> forget() async {
    await _refresh?.cancel();
    _refresh = null;
    _openToday = false;
    if (!_ready || _registeredFor == null) return;
    _registeredFor = null;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }
}

/// A push that arrives while the app is closed or in the background.
@pragma('vm:entry-point')
Future<void> pushInBackground(RemoteMessage message) =>
    dropSettledReminder(message);

/// Strava completed a habit: its reminder for that day has nothing left to
/// ask, so it must not ring before the app next opens.
Future<void> dropSettledReminder(RemoteMessage message) async {
  final d = message.data;
  if (d['kind'] != 'strava_done') return;
  final habitId = d['habitId'], date = d['localDate'];
  if (habitId is! String || date is! String) return;
  try {
    await NotificationService.instance.cancelDay(habitId, date);
  } catch (e) {
    debugPrint('Reminder not dropped: $e');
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
