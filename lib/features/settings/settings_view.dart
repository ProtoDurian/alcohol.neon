import 'package:flutter/material.dart';

import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:provider/provider.dart';

import '../../core/error_words.dart';
import '../../core/problem.dart';
import '../../data/config_repository.dart';
import '../../generated/zinc/models/configuration_res.dart';
import '../../generated/zinc/models/payment_consent_res.dart';
import '../../generated/zinc/models/update_configuration_req.dart';
import '../../session/session_controller.dart';
import '../../session/timezone_preference.dart';
import '../../theme/raised_paper.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../config/stakes_feature.dart';
import 'timezone_picker.dart';
import '../payment/consent_service.dart';
import '../payment/payment_consent_collector.dart';
import '../subscription/subscription_view.dart';

/// The last part of an IANA id, as people say it: `America/New_York` → "New
/// York".
String timezoneCity(String id) => id.split('/').last.replaceAll('_', ' ');

/// Wisp, awake and sitting, on Settings' first card.
const settingsWisp = AssetImage('assets/brand/wisp/sit.webp');

/// Account settings: "Follow phone" and the timezone, the payment card and
/// the plan, on raised paper cards with Wisp sitting on the first. Loads
/// `GET /Configuration/me` and the payment consent. The default charity is
/// the last one used for a money stake, so it has no row here.
///
/// Each change saves as soon as it is made (`PUT /Configuration/{id}`), like
/// the phone's own Settings. Only a hand-picked timezone asks first, because
/// the change can settle days that already ended in the new zone.
class SettingsView extends StatefulWidget {
  /// The card form; tests pass a fake. Defaults to Airwallex's native sheet.
  final PaymentConsentCollector Function()? collectorFactory;

  const SettingsView({super.key, this.collectorFactory});

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  ConfigurationRes? _config;

  /// The last money-stake consent zinc confirmed (`GET .../consent`).
  PaymentConsentRes? _consent;

  /// True while that GET runs.
  bool _consentLoading = false;

  /// Why the last GET failed. While set, the card's status is unknown: Retry
  /// is the only action, and an older [_consent] shows only as stale.
  Problem? _consentError;

  /// The IANA list for the picker.
  List<String> _timezones = const [];

  /// Shown while following the phone and before the config loads.
  String? _timezone;

  bool _followPhone = true;

  bool _loading = true;
  bool _saving = false;
  bool _consentBusy = false;
  bool _timezoneDiscoveryFailed = false;
  Problem? _loadError;

  /// The last failed save or payment action, shown as a card at the top,
  /// with what it was doing and how to try it again.
  Problem? _error;
  String? _errorDoing;
  VoidCallback? _errorRetry;

  /// Shows [problem] as the one error on the page, replacing any other.
  void _fail(Problem problem, String doing, VoidCallback retry) {
    _error = problem;
    _errorDoing = doing;
    _errorRetry = retry;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    final session = context.read<SessionController>();
    _followPhone = session.followPhoneTimezone;

    await _loadTimezones();

    final cfgRes = await session.configs.mine();
    if (!mounted) return;
    switch (cfgRes) {
      case Ok(:final value):
        _config = value;
        _timezone = value.principal.timezone ?? _timezone;
      case Err(:final problem):
        setState(() {
          _loading = false;
          _loadError = problem;
        });
        return;
    }

    setState(() => _loading = false);
    // A failure here leaves only the Payment section unknown, with Retry.
    await _loadConsent();
  }

  /// Reads the money-stake consent through the session, so the session's
  /// cache (which [ConsentService] trusts) and this screen share one result.
  /// Returns the consent, or null when the read failed. Never provisions.
  Future<PaymentConsentRes?> _loadConsent({bool dropStale = false}) async {
    setState(() {
      _consentLoading = true;
      if (dropStale) _consent = null;
    });
    final res = await context.read<SessionController>().refreshConsent();
    if (!mounted) return null;
    setState(() {
      _consentLoading = false;
      switch (res) {
        case Ok(:final value):
          _consent = value;
          _consentError = null;
        case Err(:final problem):
          _consentError = problem;
      }
    });
    return switch (res) {
      Ok(:final value) => value,
      Err() => null,
    };
  }

  Future<void> _loadTimezones() async {
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      if (!mounted) return;
      _timezone ??=
          context.read<SessionController>().config?.timezone ??
          local.identifier;
      final all = await FlutterTimezone.getAvailableTimezones();
      if (all.isEmpty) throw StateError('No platform timezones');
      if (!mounted) return;
      setState(() {
        _timezones = all.map((t) => t.identifier).toList()..sort();
        _timezoneDiscoveryFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _timezone ??=
            context.read<SessionController>().config?.timezone ?? 'UTC';
        _timezones = bundledTimezones();
        _timezoneDiscoveryFailed = true;
      });
    }
  }

  void _toast(String text, {Duration duration = const Duration(seconds: 4)}) =>
      showGlassToast(context, text, duration: duration);

  /// Saves [timezone] and [charityId] (the default charity, unchanged) to
  /// zinc straight away. Returns the
  /// update, or null after showing the error.
  Future<ConfigurationUpdate?> _put({
    required String timezone,
    required String? charityId,
  }) async {
    final session = context.read<SessionController>();
    final id = _config?.principal.id;
    if (id == null) return null;
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await session.configs.update(
      id,
      UpdateConfigurationReq(timezone: timezone, defaultCharityId: charityId),
    );
    if (!mounted) return null;
    switch (res) {
      case Ok(:final value):
        // Best-effort: the dashboard and habit defaults read the cached config.
        await session.refreshConfig();
        if (!mounted) return null;
        setState(() => _saving = false);
        return value;
      case Err(:final problem):
        setState(() {
          _saving = false;
          _fail(problem, 'change your timezone', () => _savePicked(timezone));
        });
        return null;
    }
  }

  /// "Follow phone" saves at once. Turning it on also moves the timezone to
  /// the phone's.
  Future<void> _setFollowPhone(bool follow) async {
    final session = context.read<SessionController>();
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await session.setFollowPhoneTimezone(follow);
    if (!mounted) return;
    setState(() {
      _saving = false;
      switch (res) {
        case Ok():
          _followPhone = follow;
          final principal = session.config;
          final cfg = _config;
          if (follow && principal != null && cfg != null) {
            // The sync PUT may have moved the timezone: rebase on it.
            _config = ConfigurationRes(
              principal: principal,
              charity: cfg.charity,
            );
            _timezone = principal.timezone ?? _timezone;
          }
        case Err(:final problem):
          _fail(
            problem,
            follow ? 'follow your phone' : 'save your timezone',
            () => _setFollowPhone(follow),
          );
      }
    });
    if (res is Ok) {
      _toast(follow ? 'Following your phone’s timezone' : 'Saved');
    }
  }

  /// Picks a timezone by hand, asks first, then saves it.
  Future<void> _pickTimezone() async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => TimezonePicker(
          timezones: {..._timezones, ?_timezone}.toList()..sort(),
          selected: _timezone,
        ),
      ),
    );
    if (picked == null || picked == _timezone || !mounted) return;
    final city = timezoneCity(picked);
    final ok = await showGlassConfirm(
      context,
      title: 'Change timezone to $city?',
      message:
          'Each habit day will end at midnight $city time. Days that have '
          'already ended in $city are settled now.',
      confirmLabel: 'Change',
      destructive: false,
    );
    if (!ok || !mounted) return;
    await _savePicked(picked);
  }

  /// Saves the timezone picked by hand.
  Future<void> _savePicked(String picked) async {
    final city = timezoneCity(picked);
    final update = await _put(
      timezone: picked,
      charityId: _config?.principal.defaultCharityId,
    );
    if (update == null || !mounted) return;
    setState(() {
      _timezone = picked;
      _config = ConfigurationRes(
        principal: update.principal,
        charity: _config?.charity,
      );
    });
    final settled = timezoneSettledMessage(picked, update.settledChecks);
    _toast(
      settled ?? 'Timezone changed to $city',
      duration: Duration(seconds: settled == null ? 4 : 8),
    );
  }

  /// Runs the full consent collection flow (confirm → native sheet → poll).
  Future<void> _setUpConsent() async {
    final session = context.read<SessionController>();
    setState(() {
      _consentBusy = true;
      _error = null;
    });
    final res = await ConsentService(
      session,
      collectorFactory: widget.collectorFactory,
    ).ensureConsent(context);
    if (!mounted) return;
    setState(() {
      _consentBusy = false;
      // Not now, or closing the card form, returns quietly.
      if (res case Err(
        :final problem,
      ) when !identical(problem, ConsentService.cancelled)) {
        _fail(problem, 'add your card', _setUpConsent);
      }
    });
    if (res case Err(
      :final problem,
    ) when identical(problem, ConsentService.cancelled)) {
      return;
    }
    // Only zinc's answer decides what the row shows, and the toast.
    final confirmed = await _loadConsent();
    if (!mounted) return;
    if (res is Ok && confirmed?.hasPaymentConsent == true) _toast('Card added');
  }

  /// Revokes consent, then re-reads it to confirm.
  Future<void> _removeConsent() async {
    final session = context.read<SessionController>();
    final userId = session.userId;
    if (userId == null) return;

    final ok = await showGlassConfirm(
      context,
      title: 'Remove your card?',
      message:
          'Staked habits stay as they are, but misses can’t be charged until '
          'you add a card again.',
      confirmLabel: 'Remove card',
    );
    if (!ok || !mounted) return;

    setState(() {
      _consentBusy = true;
      _error = null;
    });
    final res = await session.payments.revokeConsent(userId);
    if (!mounted) return;
    if (res case Err(:final problem)) {
      setState(() {
        _consentBusy = false;
        _fail(problem, 'remove your card', _removeConsent);
      });
      return;
    }
    setState(() => _consentBusy = false);
    // If the re-read fails, the old "Card on file" is dropped: the status is
    // unknown until Retry, not still on file and not confirmed gone.
    final after = await _loadConsent(dropStale: true);
    if (!mounted) return;
    if (after != null && !after.hasPaymentConsent) _toast('Card removed');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const GlassLoadingScreen();
    }
    return GlassPage(
      title: 'Settings',
      children: _loadError != null
          ? [
              ErrorPage(
                problem: _loadError!,
                screen: 'settings',
                doing: 'open Settings',
                onRetry: _load,
              ),
            ]
          : _content(context),
    );
  }

  /// The money-stake card (penalty consent), never subscription billing.
  List<Widget> _paymentRows(bool busy) {
    final consent = _consent;
    final error = _consentError;
    if (_consentBusy) {
      return const [
        GlassRow(
          leading: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          title: 'Updating your card…',
        ),
      ];
    }
    if (_consentLoading) {
      return const [
        GlassRow(
          leading: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          title: 'Checking card status…',
        ),
      ];
    }
    if (error != null || consent == null) {
      final stale = consent?.hasPaymentConsent ?? false;
      return [
        GlassRow(
          leading: const PaperTile(
            Icons.credit_card_off_outlined,
            PaperTint.sand,
          ),
          title: 'Card status unavailable',
          subtitle: stale
              ? 'Last time we checked, you had a card on file. Check '
                    'your connection and try again.'
              : 'We couldn’t check your card. Check your connection and '
                    'try again.',
          trailing: GlassButton(
            label: 'Retry',
            compact: true,
            onPressed: busy ? null : _loadConsent,
          ),
        ),
      ];
    }
    if (consent.hasPaymentConsent) {
      return [
        GlassRow(
          leading: const PaperTile(Icons.credit_card_rounded, PaperTint.sand),
          title: 'Card on file',
          subtitle:
              'Held by Airwallex. Charged only when you miss a staked day.',
        ),
        GlassRow(
          leading: const PaperTile(Icons.delete_rounded, PaperTint.rose),
          title: 'Remove card',
          destructive: true,
          chevron: false,
          onTap: busy ? null : _removeConsent,
        ),
      ];
    }
    // Not verified, but a consent exists: Airwallex still needs something.
    final incomplete = consent.status?.isNotEmpty ?? false;
    return [
      GlassRow(
        leading: const PaperTile(Icons.credit_card_rounded, PaperTint.sand),
        title: incomplete ? 'Card setup incomplete' : 'No card on file',
        subtitle: incomplete
            ? 'Finish setup to use money stakes.'
            : 'Needed only if you choose a money stake.',
        trailing: GlassButton(
          label: incomplete ? 'Finish setup' : 'Add card',
          compact: true,
          onPressed: busy ? null : _setUpConsent,
        ),
      ),
    ];
  }

  List<Widget> _content(BuildContext context) {
    final busy = _saving || _consentBusy;
    final tz = _timezone;
    return [
      if (_error case final error?)
        ErrorCard(
          problem: error,
          screen: 'settings',
          doing: _errorDoing,
          onRetry: _errorRetry,
          onDismiss: () => setState(() => _error = null),
          // A card problem here is the money-stake card: set it up again
          // here, not on the plan page.
          actions: {
            ErrorAction.changeCard: _setUpConsent,
            ErrorAction.addCard: _setUpConsent,
          },
        ),
      if (_timezoneDiscoveryFailed)
        GlassBanner(
          icon: Icons.public_off_rounded,
          title: 'Timezone list unavailable',
          body: timezoneDiscoveryNotice,
          action: GlassTextButton(label: 'Retry', onPressed: _loadTimezones),
        ),
      GlassSection(
        title: 'Timezone',
        raised: true,
        card: (card) => Stack(
          clipBehavior: Clip.none,
          children: [
            card,
            // Wisp sits on the card's top edge, near the title.
            const Positioned(
              right: 26,
              top: -112,
              width: 106,
              height: 116,
              child: ExcludeSemantics(
                child: Image(image: settingsWisp, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
        footer: _followPhone
            ? 'Your timezone moves with your phone when you travel. Each habit '
                  'day ends at midnight in it.'
            : 'Your timezone stays put when you travel. Tap it to pick a '
                  'region.',
        children: [
          GlassRow(
            leading: const PaperTile(Icons.smartphone_rounded, PaperTint.sky),
            title: 'Follow phone',
            trailing: GlassSwitch(
              value: _followPhone,
              onChanged: busy ? null : _setFollowPhone,
            ),
          ),
          GlassRow(
            leading: const PaperTile(Icons.public_rounded, PaperTint.sky),
            title: 'Timezone',
            value: tz == null ? 'Not set' : timezoneCity(tz),
            onTap: _followPhone || busy ? null : _pickTimezone,
          ),
        ],
      ),
      // The card is only for money stakes.
      if (StakesScope.on(context))
        GlassSection(
          title: 'Payment',
          raised: true,
          children: _paymentRows(busy),
        ),
      GlassSection(
        title: 'Plan',
        raised: true,
        children: [
          GlassRow(
            leading: const PaperTile(
              Icons.workspace_premium_rounded,
              PaperTint.amber,
            ),
            title: 'Subscription',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SubscriptionView())),
          ),
        ],
      ),
    ];
  }
}
