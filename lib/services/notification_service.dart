import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
// Reminders are planned days ahead: the 10-year rule set is enough and loads
// about 15x faster than latest_all on the UI isolate (the Settings timezone
// picker still loads latest_all for its full list).
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/data/latest_all.dart' as tzall;
import 'package:timezone/timezone.dart' as tz;

import '../generated/zinc/models/habit_overview_habit_res.dart';
import 'reminder_plan.dart';

/// Schedules local habit reminders at each habit's `notificationTime`, on its
/// scheduled days, for pending checks only. A core mobile feature the web app
/// can't offer. Reminders are rebuilt from the overview whenever it loads or a
/// habit is completed/skipped (cancel-all then reschedule), so they always
/// reflect the current habits and today's status.
class NotificationService {
  NotificationService({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final NotificationService instance = NotificationService();

  final DateTime Function() _now;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;

  /// Lets a test see the permission request again.
  @visibleForTesting
  void resetPermissionAsk() => _asked = false;

  /// Lets a screenshot run skip the permission request: on a simulator its
  /// system alert would cover the app.
  @visibleForTesting
  void skipPermissionAsk() => _asked = true;

  bool _fullZones = false;

  /// The 10-year set leaves out old alias names (Asia/Calcutta, Europe/Kiev)
  /// that phones report and the timezone picker offers. Load the full set
  /// once when one of [names] is missing, so no reminder is dropped.
  void _ensureZones(Iterable<String?> names) {
    if (_fullZones) return;
    final known = tz.timeZoneDatabase.locations;
    if (names.every((n) => n == null || known.containsKey(n))) return;
    tzall.initializeTimeZones();
    _fullZones = true;
  }

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final name = (await FlutterTimezone.getLocalTimezone()).identifier;
      _ensureZones([name]);
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      // Falls back to UTC if the platform can't report a timezone.
    }
    final settings = InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        // zinc's "Still open" quest push: one button that opens the app.
        notificationCategories: [
          DarwinNotificationCategory(
            'QUEST_OPEN',
            actions: [
              DarwinNotificationAction.plain(
                'check_in',
                'Check in',
                options: {DarwinNotificationActionOption.foreground},
              ),
            ],
          ),
        ],
      ),
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);
    // zinc sends quest pushes on these: "quest" buzzes, "quest_quiet" (the
    // next morning's +1) doesn't.
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        'quest',
        'Quests',
        description: 'Friends finishing, nudges and reminders',
        importance: Importance.high,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        'quest_quiet',
        'Quest updates',
        description: 'Quiet news, such as a new day in a row',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
      ),
    );
    _ready = true;
  }

  /// Asks for notification permission (prompts once on iOS). Safe to call repeatedly.
  Future<bool> requestPermission() async {
    await init();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? true;
  }

  /// Cancel and reschedule reminders for the user's enabled habits as one-shot
  /// notifications over the next [reminderHorizon] (see [planReminders]), each
  /// in the habit's own timezone. One-shots rather than weekly repeats because
  /// a repeating trigger can't skip a single day: on iOS a `dayOfWeekAndTime`
  /// trigger fires at the next matching weekday regardless of the start date,
  /// so a habit already settled today would still be nagged. Every sync
  /// re-plans the window, so today's reminder disappears once the habit is
  /// done/skipped. [todayStatus] overrides a habit's overview status (see
  /// [planReminders]).
  Future<void> syncHabits(
    List<HabitOverviewHabitRes> habits, {
    bool Function()? isCurrent,
    String? Function(HabitOverviewHabitRes habit)? todayStatus,
  }) async {
    await init();
    _ensureZones(habits.map((h) => h.timezone));
    if (isCurrent != null && !isCurrent()) return;
    // Ensure we have permission before scheduling — otherwise iOS silently drops
    // the reminders. Once per run: on Android 13+ with notifications off, every
    // request opens the system permission screen (pausing and resuming the app,
    // which reloads Today), and this runs after every Today load.
    if (!_asked) {
      _asked = true;
      await requestPermission();
    }
    if (isCurrent != null && !isCurrent()) return;
    await _plugin.cancelAll();

    const details = NotificationDetails(
      iOS: DarwinNotificationDetails(),
      android: AndroidNotificationDetails(
        'habit_reminders',
        'Habit reminders',
        channelDescription: 'Daily reminders to do your habits',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    var id = 0;
    for (final r in planReminders(
      habits,
      now: _now(),
      todayStatus: todayStatus,
    )) {
      if (isCurrent != null && !isCurrent()) return;
      // The plugin rejects one-shots in the past; one may lapse mid-sync.
      if (!r.at.isAfter(_now())) continue;
      await _plugin.zonedSchedule(
        id++,
        r.title,
        r.body,
        r.at,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: reminderDay(r.habit.id ?? '', r.at),
      );
    }
  }

  /// Fires a notification immediately (debug/test). Requests permission first and
  /// uses foreground-presentation options so it shows even while the app is open.
  Future<void> showNow({
    String title = 'Test notification',
    String body = 'If you can see this, notifications work 🎉',
  }) async {
    await requestPermission();
    const details = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        presentBanner: true,
      ),
      android: AndroidNotificationDetails(
        'habit_reminders',
        'Habit reminders',
        channelDescription: 'Daily reminders to do your habits',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(999999, title, body, details);
  }

  /// Cancels habit [habitId]'s reminders on [localDate] (`yyyy-MM-dd`), as
  /// when a push says Strava completed it while the app was closed.
  Future<void> cancelDay(String habitId, String localDate) async {
    await init();
    final day = '$habitId|$localDate';
    for (final r in await _plugin.pendingNotificationRequests()) {
      if (r.payload == day) await _plugin.cancel(r.id);
    }
  }

  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }
}
