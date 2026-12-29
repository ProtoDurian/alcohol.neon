import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/auth_service.dart';
import '../core/launch_timeline.dart';
import '../core/problem.dart';
import '../data/cause_repository.dart';
import '../data/charity_repository.dart';
import '../data/config_repository.dart';
import '../data/device_repository.dart';
import '../data/execution_repository.dart';
import '../data/habit_repository.dart';
import '../data/nfc_tag_repository.dart';
import '../data/payment_repository.dart';
import '../data/protection_repository.dart';
import '../data/subscription_repository.dart';
import '../data/user_repository.dart';
import '../data/vacation_repository.dart';
import '../generated/zinc/models/configuration_principal_res.dart';
import '../generated/zinc/models/habit_overview_response.dart';
import '../generated/zinc/models/payment_consent_res.dart';
import '../generated/zinc/models/update_configuration_req.dart';
import '../networking/api_client.dart';
import '../services/notification_service.dart';
import '../services/push_service.dart';
import '../services/live_activity_service.dart';
import '../services/widget_service.dart';
import 'session_cache.dart';
import 'timezone_preference.dart';

/// Where the signed-in user is in the bootstrap → configured journey.
enum SessionPhase { idle, bootstrapping, ready, error }

/// Runs the post-sign-in bootstrap (plan §6A): provision the zinc user, then load
/// configuration, creating it on first sign-in. Owns the zinc repositories so
/// features share one [ApiClient]. Provided after [AuthService] (see main.dart).
class SessionController extends ChangeNotifier {
  final AuthService auth;
  final UserRepository users;
  final ConfigRepository configs;
  final CharityRepository charities;
  final CauseRepository causes;
  final HabitRepository habits;
  final ExecutionRepository executions;
  final PaymentRepository payments;
  final ProtectionRepository protections;
  final VacationRepository vacations;
  final SubscriptionRepository subscriptions;
  final NfcTagRepository nfcTags;

  /// Stores the "Follow phone timezone" preference (file-backed by default).
  final TimezonePreference timezonePreference;

  /// Last launch's configuration and Today, for an instant Today on launch.
  final SessionCache cache;

  SessionController(
    AuthService auth, {
    TimezonePreference timezonePreference = const TimezonePreference(),
    SessionCache cache = const SessionCache(),
  }) : this._(auth, auth.makeApiClient(), timezonePreference, cache);

  SessionController._(
    this.auth,
    ApiClient api,
    this.timezonePreference,
    this.cache,
  ) : users = UserRepository(api),
      configs = ConfigRepository(api),
      charities = CharityRepository(api),
      causes = CauseRepository(api),
      habits = HabitRepository(api),
      executions = ExecutionRepository(api),
      payments = PaymentRepository(api),
      protections = ProtectionRepository(api),
      vacations = VacationRepository(api),
      subscriptions = SubscriptionRepository(api),
      nfcTags = NfcTagRepository(api) {
    auth.addListener(_onAuthChanged);
  }

  int _generation = 0;
  int get generation => _generation;
  Future<void> _deviceWork = Future.value();

  /// Serialize native writes and cleanup: a logout that races a platform call
  /// must clear *after* that call finishes, before the next account can sync.
  Future<void> syncDevice(int generation, Future<void> Function() action) {
    return _deviceWork = _deviceWork
        .then((_) async {
          if (generation != _generation ||
              auth.status != AuthStatus.authenticated) {
            return;
          }
          await action();
        })
        .catchError((Object _) {
          debugPrint('Could not sync optional device integrations.');
        });
  }

  void _clearSession() {
    _generation++;
    _userId = null;
    _config = null;
    _timezoneNotice = null;
    _consent = null;
    _timezoneSync = null;
    _cachedStale = false;
    _cachedOverview = null;
    _overviewPrefetch = null;
    _error = null;
    _phase = SessionPhase.idle;
    _deviceWork = _deviceWork.then((_) async {
      await WidgetService.instance.clear();
      await LiveActivityService.instance.end();
      await PushService.instance.forget();
      try {
        await NotificationService.instance.cancelAll();
      } catch (_) {
        debugPrint('Could not cancel optional device notifications.');
      }
    });
  }

  void _onAuthChanged() {
    if (auth.status == AuthStatus.authenticated) return;
    _clearSession();
    cache.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    auth.removeListener(_onAuthChanged);
    _generation++;
    super.dispose();
  }

  SessionPhase _phase = SessionPhase.idle;
  Problem? _error;
  String? _userId;
  ConfigurationPrincipalRes? _config;
  PaymentConsentRes? _consent;
  bool _followPhoneTimezone = true;
  Future<bool>? _timezoneSync;
  String? _timezoneNotice;
  HabitOverviewResponse? _cachedOverview;
  bool _cachedStale = false;

  /// Whether the saved Today is from an earlier day than today (shown dimmed
  /// until the fresh one lands; statuses may be yesterday's).
  bool get cachedOverviewStale => _cachedStale;
  Future<Result<HabitOverviewResponse>>? _overviewPrefetch;

  /// Today's overview from the last launch (same day), taken once by the
  /// dashboard so it can show Today before the fresh one arrives.
  HabitOverviewResponse? takeCachedOverview() {
    final o = _cachedOverview;
    _cachedOverview = null;
    return o;
  }

  /// The overview request bootstrap started alongside its own reads, taken
  /// once by the dashboard's first load instead of starting another.
  Future<Result<HabitOverviewResponse>>? takeOverviewPrefetch() {
    final f = _overviewPrefetch;
    _overviewPrefetch = null;
    return f;
  }

  SessionPhase get phase => _phase;
  Problem? get error => _error;

  /// zinc user id (== Logto `sub`). Cached for the `/{userId}/…` endpoints in later
  /// milestones (habits, payments).
  String? get userId => _userId;
  ConfigurationPrincipalRes? get config => _config;

  /// Returns and clears the message for days the last timezone sync settled
  /// (see [timezoneSettledMessage]); the dashboard shows it once.
  String? takeTimezoneNotice() {
    final notice = _timezoneNotice;
    _timezoneNotice = null;
    return notice;
  }

  /// The user's cached payment consent (`GET /Payment/{userId}/consent`), loaded
  /// during bootstrap and refreshed via [refreshConsent]. `null` until first loaded
  /// (or if the load failed).
  PaymentConsentRes? get consent => _consent;

  /// Whether the user currently has an active payment consent on file. This is the
  /// single source of truth for gating staked habits — derived from the zinc
  /// `/consent` GET, **never** the Logto JWT claim (which can be stale).
  bool get hasPaymentConsent => _consent?.hasPaymentConsent ?? false;

  /// The local "Follow phone timezone" preference (default ON), loaded during
  /// bootstrap. While ON, [syncDeviceTimezone] keeps Configuration.Timezone —
  /// zinc's timezone for every daily habit check — equal to the phone's.
  bool get followPhoneTimezone => _followPhoneTimezone;

  /// Provision the user (idempotent) then resolve configuration. Safe to re-run
  /// (e.g. on retry, or re-entering the authed shell after a previous sign-in).
  Future<void> bootstrap() async {
    _clearSession();
    final generation = _generation;
    _error = null;
    _setPhase(SessionPhase.bootstrapping);

    final claims = await auth.claims();
    if (generation != _generation) return;
    final uid = _userId = claims?.sub;
    LaunchTimeline.mark('bootstrap-claims');

    // Saved today on this device: show Today now and refresh it behind the
    // scenes. A failure below still lands on the error screen.
    if (uid != null) {
      final snapshot = await cache.load(uid);
      if (generation != _generation) return;
      if (snapshot != null) {
        _config = snapshot.config;
        _cachedOverview = snapshot.overview;
        final now = DateTime.now();
        final at = snapshot.savedAt;
        _cachedStale =
            at.year != now.year || at.month != now.month || at.day != now.day;
        LaunchTimeline.mark('bootstrap-cached');
        _setPhase(SessionPhase.ready);
      }
    }

    // Fetch the access token first: if it's expired the SDK refreshes via the
    // refresh token, which also re-stores a fresh id_token. Reading idToken after
    // that means a mid-session expiry self-heals instead of sending a stale token
    // to POST /User (zinc validates the id_token's lifetime). It also means the
    // parallel requests below all reuse that one fresh token.
    final String? accessToken;
    try {
      accessToken = await auth.zincAccessToken();
    } catch (e) {
      // No token for now (offline, Logto slow): a retryable error page.
      if (generation != _generation) return;
      return _fail(Problem.network(e));
    }
    final idToken = await auth.idToken();
    LaunchTimeline.mark('bootstrap-tokens');
    if (generation != _generation) return;
    if (idToken == null || accessToken == null) {
      return _fail(
        Problem.local(
          'Could not read sign-in tokens',
          type: 'neon:auth',
          detail:
              'No id/access token available after sign-in. Try signing in again.',
        ),
      );
    }

    // The reads below don't depend on each other, and Today's overview doesn't
    // depend on them, so they all start at once; only the 404 paths (first
    // sign-in, no configuration yet) change what happens next.
    // A saved Today already has its dashboard refreshing itself; a prefetch
    // then would go unused, or be taken stale by a later reload.
    if (uid != null && _phase != SessionPhase.ready) {
      _overviewPrefetch = habits.overview(uid);
    }
    final meReq = users.me();
    var cfgReq = configs.mine();
    final consentReq = uid == null ? null : payments.consent(uid);
    final followReq = timezonePreference.loadFollowPhone();

    // Ensure the zinc user exists. We check with GET /User/Me/All first rather than
    // blindly POSTing: POST /User is create-only (INSERT on the JWT sub) and throws a
    // server-side UniqueConstraintException + error log on every returning sign-in.
    // So: 200 ⇒ already provisioned; 404 ⇒ first sign-in, create now.
    final me = await meReq;
    if (generation != _generation) return;
    if (me case Err(:final problem)) {
      if (problem.status == 404) {
        final created = await users.create(
          idToken: idToken,
          accessToken: accessToken,
        );
        if (generation != _generation) return;
        // Tolerate a 409 in case of a concurrent first-sign-in race.
        if (created case Err(
          problem: final p,
        ) when p.status != 409 && !p.title.toLowerCase().contains('conflict')) {
          return _fail(p);
        }
        // The parallel reads ran before the user existed; read again.
        _overviewPrefetch = null;
        cfgReq = configs.mine();
      } else {
        return _fail(problem);
      }
    }

    // The user exists in zinc now. After an Apple sign-in, hand zinc Apple's
    // one-use code while it is fresh (5 minutes); never hold up sign-in.
    final appleCode = auth.takeAppleCode();
    if (appleCode != null && uid != null) {
      unawaited(_saveAppleCode(uid, appleCode));
    }

    // Device-local preference, read before the timezone sync below uses it.
    final followPhone = await followReq;
    if (generation != _generation) return;
    _followPhoneTimezone = followPhone;

    final cfg = await cfgReq;
    if (generation != _generation) return;
    switch (cfg) {
      case Ok(:final value):
        _config = value.principal;
        // Follow the phone before Today's fresh load counts on it, so the
        // dashboard (and the reminders it plans) uses the new timezone. When
        // it moves, the prefetched overview is from the old one: drop it, and
        // the dashboard reloads on the config change.
        if (await syncDeviceTimezone()) _overviewPrefetch = null;
      case Err(:final problem) when problem.status == 404:
        // No configuration yet (first sign-in): create it with the phone's
        // timezone and no default charity. The first charity the user picks
        // for a staked habit becomes the default (see [rememberCharity]).
        _overviewPrefetch = null;
        final created = await configs.create(
          timezone: await deviceTimezone() ?? 'UTC',
        );
        if (generation != _generation) return;
        switch (created) {
          case Ok(:final value):
            _config = value;
          case Err(:final problem) when problem.status == 409:
            // Another device created it first (zinc's EntityConflict): read
            // it and carry on as for an existing configuration. Only a 409
            // counts; an older zinc's 500 stays an error.
            final reread = await configs.mine();
            if (generation != _generation) return;
            switch (reread) {
              case Ok(:final value):
                _config = value.principal;
                await syncDeviceTimezone();
              case Err(:final problem):
                return _fail(problem);
            }
          case Err(:final problem):
            return _fail(problem);
        }
      case Err(:final problem):
        _overviewPrefetch = null;
        return _fail(problem);
    }
    if (generation != _generation) return;
    // Payment consent lets the habit editor gate staked habits
    // synchronously (off `hasPaymentConsent`). Best-effort: a failure
    // leaves consent unknown and the editor runs the consent flow on demand.
    if (await consentReq case Ok(:final value)) _consent = value;
    if (generation != _generation) return;
    final config = _config;
    if (uid != null && config != null) cache.saveConfig(uid, config);
    LaunchTimeline.mark('bootstrap-ready');
    _setPhase(SessionPhase.ready);
    _registerPush(generation);
  }

  /// Re-reads `GET /Payment/{userId}/consent` and refreshes the cached consent so
  /// dependent screens (habit editor gate, settings consent card) reflect a newly
  /// set-up or revoked payment method. Returns the result so the caller can surface
  /// a failure; on success it notifies listeners. Leaves the cache intact when the
  /// refresh fails. Truth is always this GET, never the Logto claim.
  Future<Result<PaymentConsentRes>> refreshConsent() async {
    final uid = _userId;
    final generation = _generation;
    if (uid == null) return const Err(Problem.unauthenticated);
    final res = await payments.consent(uid);
    if (generation != _generation) return const Err(Problem.unauthenticated);
    switch (res) {
      case Ok(:final value):
        _consent = value;
        notifyListeners();
        return Ok(value);
      case Err(:final problem):
        return Err(problem);
    }
  }

  /// Makes [charityId] the default charity: the last one a habit was saved
  /// with for a money stake, pre-filled in the next stake. Keeps the
  /// timezone. Best-effort: on failure the default stays as it was and the
  /// next staked habit tries again.
  Future<void> rememberCharity(String charityId) async {
    final generation = _generation;
    final cfg = _config;
    final id = cfg?.id;
    if (cfg == null || id == null) return;
    if (cfg.defaultCharityId == charityId) return;
    final res = await configs.update(
      id,
      UpdateConfigurationReq(
        timezone: cfg.timezone,
        defaultCharityId: charityId,
      ),
    );
    if (generation != _generation) return;
    if (res case Ok(:final value)) {
      _config = value.principal;
      final uid = _userId;
      if (uid != null) cache.saveConfig(uid, value.principal);
      notifyListeners();
    }
  }

  /// Re-reads `GET /Configuration/me` and refreshes the cached principal so
  /// dependent screens (dashboard / habit defaults) see a new timezone or default
  /// charity after the settings screen saves. Returns the result so the caller can
  /// surface a failure; on success it notifies listeners. Leaves the cache intact
  /// (and does not flip the phase) when the refresh fails.
  Future<Result<ConfigurationPrincipalRes>> refreshConfig() async {
    final generation = _generation;
    final res = await configs.mine();
    if (generation != _generation) return const Err(Problem.unauthenticated);
    switch (res) {
      case Ok(:final value):
        _config = value.principal;
        final uid = _userId;
        if (uid != null) cache.saveConfig(uid, value.principal);
        notifyListeners();
        return Ok(value.principal);
      case Err(:final problem):
        return Err(problem);
    }
  }

  /// Follow-the-phone: when [followPhoneTimezone] is ON and the device's IANA
  /// timezone differs from Configuration.Timezone, `PUT /Configuration/{id}`
  /// with the phone's timezone (the default charity, or none, unchanged) and
  /// notify. zinc then re-times pending checks. Returns whether the timezone changed.
  /// Best-effort: a failed PUT leaves the config as is and is retried on the
  /// next launch / resume. Concurrent calls share one in-flight sync.
  Future<bool> syncDeviceTimezone() {
    final running = _timezoneSync;
    if (running != null) return running;
    late final Future<bool> sync;
    sync = _syncDeviceTimezone().whenComplete(() {
      if (identical(_timezoneSync, sync)) _timezoneSync = null;
    });
    return _timezoneSync = sync;
  }

  Future<bool> _syncDeviceTimezone() async {
    final generation = _generation;
    final cfg = _config;
    final id = cfg?.id;
    if (cfg == null || id == null) return false;
    if (!_followPhoneTimezone) return false;
    final device = await deviceTimezone();
    if (generation != _generation) return false;
    if (!shouldSyncTimezone(
      followPhone: _followPhoneTimezone,
      deviceTimezone: device,
      configuredTimezone: cfg.timezone,
    )) {
      return false;
    }
    final res = await configs.update(
      id,
      UpdateConfigurationReq(
        timezone: device,
        defaultCharityId: cfg.defaultCharityId,
      ),
    );
    if (generation != _generation) return false;
    if (res case Ok(:final value)) {
      _config = value.principal;
      _timezoneNotice =
          timezoneSettledMessage(device!, value.settledChecks) ??
          _timezoneNotice;
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Persists the "Follow phone timezone" preference. Turning it ON
  /// immediately syncs Configuration.Timezone to the phone (see
  /// [syncDeviceTimezone]); turning it OFF keeps the current timezone.
  Future<Result<void>> setFollowPhoneTimezone(bool follow) async {
    try {
      await timezonePreference.saveFollowPhone(follow);
    } catch (e) {
      return Err(
        Problem.local(
          'Could not save the timezone preference',
          type: 'neon:storage',
          detail: '$e',
        ),
      );
    }
    _followPhoneTimezone = follow;
    notifyListeners();
    if (follow) await syncDeviceTimezone();
    return const Ok(null);
  }

  void _fail(Problem problem) {
    _error = problem;
    _setPhase(SessionPhase.error);
  }

  /// Gives zinc Apple's [code] (zinc keeps Apple's token, to disconnect
  /// Apple on deletion) and remembers this user signs in with Apple. A
  /// failure never stops the sign-in; deletion asks Apple again instead.
  Future<void> _saveAppleCode(String userId, String code) async {
    await auth.nativeStore.markSignedInWithApple(userId);
    final res = await users.saveAppleCode(code);
    if (res case Err(:final problem)) {
      debugPrint('Could not give zinc the Apple code: ${problem.title}');
    }
  }

  /// Sends this phone's push token to zinc, so its pushes reach this phone.
  void _registerPush(int generation) {
    final uid = _userId;
    if (uid == null) return;
    syncDevice(
      generation,
      () => PushService.instance.register(
        uid,
        DeviceRepository(auth.makeApiClient()),
      ),
    );
  }

  void _setPhase(SessionPhase phase) {
    _phase = phase;
    notifyListeners();
  }
}
