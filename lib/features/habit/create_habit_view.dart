import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/friend_stake_repository.dart';
import '../../data/proof_repository.dart';
import '../../data/strava_repository.dart';
import '../../generated/zinc/models/charity_principal_res.dart';
import '../../generated/zinc/models/create_habit_req.dart';
import '../../services/notification_service.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../charity/charity_picker.dart';
import '../nfc/link_tag_flow.dart';
import '../payment/consent_service.dart';
import '../strava/strava_settings.dart';
import '../strava/strava_view.dart';
import '../subscription/subscription_view.dart';
import '../subscription/tier.dart';
import 'create_habit_sheets.dart';
import 'flow_widgets.dart';
import 'habit_draft.dart';
import 'habit_editor_view.dart';

const _steps = ['Habit', 'Time', 'Proof', 'Stake'];
const _review = 4;

enum _Strava { loading, hidden, ready, error }

/// New habit: 4 steps (habit, time, proof, stake), then a review, as in the
/// approved mockup. Edit stays in [HabitEditorView]. Pops `true` once the
/// habit exists, so Today reloads.
class CreateHabitView extends StatefulWidget {
  const CreateHabitView({super.key});

  /// Asks for notification access; true when reminders can show.
  @visibleForTesting
  static Future<bool> Function() askNotifications =
      NotificationService.instance.requestPermission;

  /// The wall clock, for the first day and the time left today.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  @override
  State<CreateHabitView> createState() => _CreateHabitViewState();
}

class _CreateHabitViewState extends State<CreateHabitView> {
  final _draft = HabitDraft();
  final _name = TextEditingController();
  final _nameFocus = FocusNode();

  int _step = 0;

  /// Opened from the review: Back and the button return straight there.
  bool _fromReview = false;
  String _nameBefore = '';
  String? _error;
  Problem? _problem;
  bool _creating = false;
  Timer? _tick;

  _Strava _strava = _Strava.loading;
  String? _tier;
  String? _stravaMinTier;
  bool _stravaConnected = false;
  List<String> _sportOptions = const [];

  /// Active habits seen at the last limit check, so an unknown create
  /// result can find the habit it made.
  Set<String> _activeIds = {};

  SessionController get _session => context.read<SessionController>();
  String get _zone => _session.config?.timezone ?? 'UTC';

  @override
  void initState() {
    super.initState();
    _name.addListener(() {
      _draft.name = _name.text;
      if (_error != null && _step == 0) setState(() => _error = null);
    });
    _prefillCharity();
    _loadStrava();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkLimit());
    // The review counts down to midnight when today counts.
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _step == _review) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _prefillCharity() async {
    final id = _session.config?.defaultCharityId;
    if (id == null || id.isEmpty) return;
    _draft.charityId = id;
    final res = await _session.charities.byId(id);
    if (!mounted) return;
    if (res case Ok(:final value)) {
      setState(() => _draft.charityName = value.principal.name);
    }
  }

  Future<void> _loadStrava() async {
    final uid = _session.userId;
    if (uid == null) return;
    setState(() => _strava = _Strava.loading);
    final api = _session.auth.makeApiClient();
    final pluginsCall = ProofRepository(api).plugins();
    final statusCall = StravaRepository(api).status(uid);
    final tierCall = _session.subscriptions.current(uid);
    final plugins = await pluginsCall;
    final status = await statusCall;
    final tier = await tierCall;
    if (!mounted) return;
    setState(() {
      if (tier case Ok(:final value)) _tier = value.tier;
      switch ((plugins, status)) {
        case (Ok(value: final ps), Ok(value: final st)):
          final m = ps.where((p) => p.key == stravaPluginKey).firstOrNull;
          _stravaMinTier = m?.minTier;
          _sportOptions = sportTypesFromSchema(m?.settingsSchema);
          _stravaConnected = st.connected;
          _strava = m == null ? _Strava.hidden : _Strava.ready;
        case (_, Err(:final problem)) when problem.status == 404:
          _strava = _Strava.hidden;
        case _:
          _strava = _Strava.error;
      }
      // A plan that no longer includes Strava drops it from the draft.
      if (!_stravaAllowed) _draft.strava = const [];
    });
  }

  bool get _stravaAllowed => tierMeets(_tier, _stravaMinTier);

  /// The account zone's wall clock.
  DateTime _now() {
    final now = CreateHabitView.clock();
    try {
      if (tz.timeZoneDatabase.locations.isEmpty) tzdata.initializeTimeZones();
      final t = tz.TZDateTime.from(now, tz.getLocation(_zone));
      return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
    } catch (_) {
      return now;
    }
  }

  // ---- Limits --------------------------------------------------------------

  /// Checks the plan's active habit limit with live values. False, after
  /// explaining, when the user is at it. Unknown counts never block: zinc
  /// still enforces the limit on create.
  Future<bool> _checkLimit() async {
    final uid = _session.userId;
    if (uid == null) return true;
    final overviewCall = _session.habits.overview(uid);
    final subCall = _session.subscriptions.current(uid);
    final plansCall = _session.subscriptions.plans();
    final overview = await overviewCall;
    final sub = await subCall;
    final plans = await plansCall;
    if (!mounted) return false;
    final Set<String> active;
    switch (overview) {
      case Ok(:final value):
        active = {
          for (final h in value.habits ?? const [])
            if (h.enabled && h.id != null) h.id!,
        };
        _activeIds = active;
      case Err():
        return true;
    }
    final tier = switch (sub) {
      Ok(:final value) => value.tier,
      Err() => null,
    };
    final plan = switch (plans) {
      Ok(:final value) =>
        value
            .where((p) => p.key?.toLowerCase() == tier?.toLowerCase())
            .firstOrNull,
      Err() => null,
    };
    final max = plan?.habitsMax;
    if (plan == null || plan.habitsUnlimited || max == null) return true;
    if (active.length < max) return true;
    await _showLimit(active.length, max);
    return false;
  }

  Future<void> _showLimit(int active, int max) async {
    final pick = await showHabitLimit(context, active: active, max: max);
    if (!mounted || pick == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => pick == 'plans'
            ? const SubscriptionView()
            : const _ActiveHabitsPage(),
      ),
    );
    if (mounted) _loadStrava();
  }

  // ---- Navigation ----------------------------------------------------------

  bool _validate() {
    if (_name.text.trim().isEmpty) {
      setState(() {
        _error = 'Give your habit a name.';
        _step = 0;
      });
      _nameFocus.requestFocus();
      return false;
    }
    if (_draft.days.isEmpty) {
      setState(() {
        _error = 'Pick at least 1 day.';
        _step = 1;
      });
      return false;
    }
    return true;
  }

  void _go(int step) => setState(() {
    _step = step;
    _fromReview = false;
    _error = null;
    _problem = null;
  });

  void _next() {
    if (_step == _review) {
      _submit();
      return;
    }
    if (!_validate()) return;
    _name.text = _name.text.trim();
    FocusScope.of(context).unfocus();
    _go(_fromReview ? _review : _step + 1);
  }

  void _edit(int step) {
    _nameBefore = _name.text;
    setState(() {
      _step = step;
      _fromReview = true;
      _problem = null;
    });
  }

  void _back() {
    if (_fromReview) {
      // An incomplete change keeps the last valid answer.
      if (_name.text.trim().isEmpty) _name.text = _nameBefore;
      FocusScope.of(context).unfocus();
      _go(_review);
    } else if (_step > 0) {
      _go(_step == _review ? 3 : _step - 1);
    } else {
      _close();
    }
  }

  Future<void> _close() async {
    if (_creating) return;
    if (_draft.dirty && !await confirmDiscard(context)) return;
    if (mounted) Navigator.of(context).pop();
  }

  // ---- Step 2: time --------------------------------------------------------

  Future<void> _pickRepeat() async {
    final days = await pickRepeat(context, _draft.days);
    if (days != null && mounted) setState(() => _draft.days = days);
  }

  Future<void> _pickHabitTime() async {
    final pick = await pickFlowTime(
      context,
      title: 'Habit time',
      current: _draft.habitTime,
      zone: _zone,
    );
    if (pick == null || !mounted) return;
    setState(() => _error = _draft.setHabitTime(pick.time));
  }

  Future<void> _pickReminder() async {
    final localizations = MaterialLocalizations.of(context);
    final h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    while (true) {
      if (!mounted) return;
      final pick = await pickReminder(
        context,
        draft: _draft,
        format: (t) =>
            localizations.formatTimeOfDay(t, alwaysUse24HourFormat: h24),
      );
      if (pick == null || !mounted) return;
      if (pick == 'off') {
        setState(() => _draft.setCustomReminder(null));
        return;
      }
      if (pick == 'custom') {
        final time = await pickFlowTime(
          context,
          title: 'Reminder time',
          current: _draft.reminder,
          zone: _zone,
        );
        if (!mounted) return;
        // Cancel goes back to the quick picks.
        if (time == null) continue;
        if (time.time == null || await _allowReminders()) {
          setState(() => _draft.setCustomReminder(time.time));
        }
        return;
      }
      final offset = int.parse(pick.split(':').last);
      if (await _allowReminders()) {
        setState(() {
          _error = null;
          _draft.setReminderOffset(offset);
        });
      }
      return;
    }
  }

  /// Asks for notification access only when setting a reminder. Open
  /// settings keeps the reminder; Continue without reminders drops it.
  Future<bool> _allowReminders() async {
    if (await CreateHabitView.askNotifications()) return true;
    if (!mounted) return false;
    final open = await askRemindersOff(context);
    if (open != true) return false;
    if (Platform.isIOS) {
      await launchUrl(Uri.parse('app-settings:'));
    } else {
      try {
        await const MethodChannel(
          'neon/settings',
        ).invokeMethod<void>('openNotificationSettings');
      } on Exception {
        // No settings screen to open: the reminder is still saved.
      }
    }
    return true;
  }

  // ---- Step 3: proof -------------------------------------------------------

  Future<void> _pickStrava() async {
    if (_strava == _Strava.error) return _loadStrava();
    if (!_stravaAllowed) {
      if (await askPlans(context) != true || !mounted) return;
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const SubscriptionView()));
      if (!mounted) return;
      await _loadStrava();
      if (!mounted || !_stravaAllowed) return;
    }
    if (!_stravaConnected) {
      if (await askConnectStrava(context) != true || !mounted) return;
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const StravaView()));
      if (!mounted) return;
      await _loadStrava();
      if (!mounted) return;
      if (!_stravaConnected) {
        showGlassToast(
          context,
          'Strava didn’t connect. You can still check in by hand.',
        );
        return;
      }
    }
    final sports = await pickSports(
      context,
      options: _sportOptions,
      current: _draft.strava,
    );
    if (sports != null && mounted) setState(() => _draft.strava = sports);
  }

  Future<void> _pickNfc() async {
    final on = await askNfcTag(context, on: _draft.nfc);
    if (on != null && mounted) setState(() => _draft.nfc = on);
  }

  // ---- Step 4: stake -------------------------------------------------------

  /// Give to charity: the amount first, then the charity. Cancelling the
  /// charity returns to the amount.
  Future<void> _pickMoney() async {
    var cents = _draft.stakeCents;
    while (mounted) {
      final picked = await pickStakeAmount(
        context,
        current: cents,
        hasMoney: _draft.staked,
      );
      if (picked == null || !mounted) return;
      if (picked == 0) {
        setState(() {
          _draft.stakeCents = 0;
          _draft.charityId = _session.config?.defaultCharityId;
        });
        return;
      }
      cents = picked;
      final charity = await Navigator.of(context).push<CharityPrincipalRes>(
        MaterialPageRoute(
          builder: (_) => CharityPicker(
            repository: _session.charities,
            causeRepository: _session.causes,
            selectedId: _draft.charityId,
          ),
        ),
      );
      if (!mounted) return;
      if (charity == null) continue;
      setState(() {
        _draft.stakeCents = cents;
        _draft.charityId = charity.id;
        _draft.charityName = charity.name;
      });
      return;
    }
  }

  Future<void> _pickFriends() async {
    final uid = _session.userId;
    if (uid == null) return;
    final picked = await pickStakeFriends(
      context,
      repository: FriendRepository(_session.auth.makeApiClient()),
      userId: uid,
      current: _draft.friends,
    );
    if (picked != null && mounted) setState(() => _draft.friends = picked);
  }

  // ---- Create --------------------------------------------------------------

  Future<void> _submit() async {
    if (_creating || !_validate()) return;
    final uid = _session.userId;
    if (uid == null) return;
    setState(() {
      _creating = true;
      _problem = null;
    });
    if (!await _checkLimit()) {
      if (mounted) setState(() => _creating = false);
      return;
    }
    if (!mounted) return;
    // Money needs a card first. After consent the review comes back for
    // Create habit; friends alone never ask for a card.
    if (_draft.staked && !_session.hasPaymentConsent) {
      final res = await ConsentService(_session).ensureConsent(context);
      if (!mounted) return;
      setState(() => _creating = false);
      if (res case Err(
        :final problem,
      ) when !identical(problem, ConsentService.cancelled)) {
        await _cardFailed(problem);
      }
      return;
    }
    final name = _name.text.trim();
    final res = await _session.habits.create(
      uid,
      CreateHabitReq(
        task: name,
        daysOfWeek: [
          for (final (key, _) in weekDays)
            if (_draft.days.contains(key)) key,
        ],
        habitTime: _wire(_draft.habitTime),
        notificationTime: _wire(_draft.reminder, seconds: true),
        stake: _draft.staked
            ? (_draft.stakeCents / 100).toStringAsFixed(2)
            : '0',
        charityId: _draft.staked ? _draft.charityId : null,
        timezone: _zone,
      ),
    );
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        return _finish(uid, value.habitId);
      case Err(:final problem) when isTierProblem(problem):
        setState(() => _creating = false);
        await _checkLimit();
      case Err(:final problem):
        // An unknown result may still have made the habit: look before
        // offering a retry, so there's never a second one.
        if (problem.status == 0 || problem.status >= 500) {
          final made = await _findCreated(uid, name);
          if (!mounted) return;
          if (made != null) return _finish(uid, made);
        }
        setState(() {
          _creating = false;
          _problem = problem;
        });
    }
  }

  Future<String?> _findCreated(String uid, String name) async {
    final res = await _session.habits.overview(uid);
    if (res case Ok(:final value)) {
      for (final h in value.habits ?? const []) {
        if (h.name == name && h.id != null && !_activeIds.contains(h.id)) {
          return h.id;
        }
      }
    }
    return null;
  }

  Future<void> _cardFailed(Problem problem) async {
    final pick = await showFlowSheet<bool>(
      context,
      title: 'Card setup didn’t finish',
      children: (sheet) => [
        FlowText(problem.displayMessage),
        const SizedBox(height: 16),
        FlowButton(
          label: 'Try again',
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
        sheetGap,
        FlowButton(
          label: 'Remove money',
          remove: true,
          onPressed: () => Navigator.of(sheet).pop(false),
        ),
      ],
    );
    if (!mounted || pick == null) return;
    if (pick) return _submit();
    setState(() => _draft.stakeCents = 0);
  }

  /// After Create: friends, Strava and the tag finish setup. A failure names
  /// what isn't set up and what is already active; the habit stays.
  Future<void> _finish(String uid, String habitId) async {
    if (_draft.staked && _draft.charityId != null) {
      await _session.rememberFirstCharity(_draft.charityId!);
    }
    final api = _session.auth.makeApiClient();
    final failed = <String>[];
    if (_draft.friends.isNotEmpty) {
      final res = await FriendStakeRepository(
        api,
      ).set(uid, habitId, [for (final f in _draft.friends) f.userId]);
      if (res case Err()) failed.add('Your friends weren’t added.');
    }
    if (_draft.strava.isNotEmpty) {
      final res = await ProofRepository(api).bind(
        uid,
        habitId,
        pluginKey: stravaPluginKey,
        settings: encodeStravaSettings(_draft.strava),
      );
      if (res case Err()) failed.add('Strava didn’t connect.');
    }
    if (!mounted) return;
    final name = _name.text.trim();
    if (_draft.nfc && await _askToScan(name) && mounted) {
      if (!await runLinkTagFlow(context, habitId: habitId, habitName: name)) {
        failed.add('The NFC tag isn’t linked.');
      }
    }
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (failed.isEmpty) {
      final first = _draft.firstDay(_now());
      final today = _now();
      showGlassToast(
        context,
        first.day == today.day && first.month == today.month
            ? 'Habit created. It starts today.'
            : 'Habit created. It starts ${shortDate(first)}.',
      );
      navigator.pop(true);
      return;
    }
    final message = [
      'Habit created.',
      ...failed,
      'Check in by hand.',
      if (_draft.staked) 'Your ${usd(_draft.stakeCents)} stake still applies.',
    ].join(' ');
    final finish = await showGlassSheet<bool>(
      context,
      dismissible: false,
      (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FlowText(message, top: 0, bold: true),
              const SizedBox(height: 16),
              FlowButton(
                label: 'Finish setup',
                onPressed: () => Navigator.of(sheet).pop(true),
              ),
              sheetGap,
              FlowButton(
                label: 'Done',
                alt: true,
                onPressed: () => Navigator.of(sheet).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (finish == true) {
      navigator.pushReplacement(
        MaterialPageRoute<bool>(
          builder: (_) => HabitEditorView(habitId: habitId),
        ),
        result: true,
      );
    } else {
      navigator.pop(true);
    }
  }

  /// Link the tag now, or Later in Edit.
  Future<bool> _askToScan(String name) async =>
      await showFlowSheet<bool>(
        context,
        title: 'Link your NFC tag',
        cancelLabel: 'Later',
        children: (sheet) => [
          FlowText('Hold your phone near the sticker for “$name”.'),
          const SizedBox(height: 16),
          FlowButton(
            label: 'Scan tag',
            onPressed: () => Navigator.of(sheet).pop(true),
          ),
        ],
      ) ??
      false;

  static String? _wire(TimeOfDay? t, {bool seconds = false}) {
    if (t == null) return null;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}${seconds ? ':00' : ''}';
  }

  // ---- Build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    context.watch<SessionController>();
    final cupertino = isCupertino(context);
    final review = _step == _review;
    final atRoot = _step == 0 && !_fromReview && !_draft.dirty;
    return PopScope(
      // iOS: swipe down closes an untouched flow; the header's drag asks
      // first otherwise. Android: Back goes back 1 step.
      canPop: cupertino ? !_draft.dirty : atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        cupertino ? _close() : _back();
      },
      child: AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Column(
            children: [
              _header(cupertino, review),
              if (!review) _ProgressBar(step: _step),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    21,
                    (MediaQuery.sizeOf(context).height * 0.04).clamp(22, 42),
                    21,
                    24,
                  ),
                  children: [
                    ..._page(review),
                    if (_error != null)
                      FlowText(
                        _error!,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFFFDA4AF)
                            : const Color(0xFFB91C1C),
                      ),
                    if (_problem != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: GlassBanner(
                          icon: Icons.error_outline_rounded,
                          title: _problem!.displayMessage,
                          error: true,
                        ),
                      ),
                  ],
                ),
              ),
              _footer(review),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(bool cupertino, bool review) {
    final theme = Theme.of(context);
    final title = review
        ? 'New habit'
        : _fromReview
        ? _steps[_step]
        : '${_step + 1} of 4 · ${_steps[_step]}';
    final showBack = _step > 0 || _fromReview;
    final back = !showBack
        ? const SizedBox(width: 44)
        : cupertino
        ? Semantics(
            button: true,
            label: 'Back',
            child: Pressable(
              onTap: _back,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: GlassTokens.of(context).fill,
                  border: Border.all(color: GlassTokens.of(context).edge),
                ),
                child: const Icon(Icons.chevron_left_rounded, size: 26),
              ),
            ),
          )
        : IconButton(
            tooltip: 'Back',
            onPressed: _back,
            icon: const Icon(Icons.arrow_back_rounded),
          );
    final titleText = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium?.copyWith(
        fontSize: cupertino ? 17 : 20,
        fontWeight: cupertino ? FontWeight.w600 : FontWeight.w500,
      ),
    );
    return GestureDetector(
      // Swipe down on the header closes, asking first when needed.
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) > 300) _close();
      },
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (cupertino) Center(child: titleText),
                Row(
                  children: [
                    back,
                    if (!cupertino) ...[
                      const SizedBox(width: 8),
                      Expanded(child: titleText),
                    ] else
                      const Spacer(),
                    FlowTextButton('Close', onPressed: _close),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(bool review) {
    final t = GlassTokens.of(context);
    final theme = Theme.of(context);
    final needsCard = _draft.staked && !_session.hasPaymentConsent;
    final label = review
        ? _creating
              ? 'Creating…'
              : needsCard
              ? 'Set up card'
              : 'Create habit'
        : _fromReview
        ? 'Back to review'
        : _step == 3
        ? 'Review habit'
        : 'Continue';
    final warn = review ? _todayWarning() : null;
    final note = theme.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      color: t.muted,
    );
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.fill,
            border: Border(top: BorderSide(color: t.edge)),
          ),
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 11, 18, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (warn != null) _LateNotice(text: warn),
                  if (review && _draft.staked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${usd(_draft.stakeCents)} to '
                                  '${_draft.charityName ?? 'your charity'} '
                                  'per miss.\n',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const TextSpan(text: 'Nothing is charged now.'),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: note,
                      ),
                    ),
                  FlowButton(label: label, busy: _creating, onPressed: _next),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "Today counts. 10 minutes left to check in." when today counts and
  /// money is at stake.
  String? _todayWarning() {
    if (!_draft.staked || !_todayCounts) return null;
    return todayCountsLine(_now());
  }

  bool get _todayCounts {
    final now = _now();
    final first = _draft.firstDay(now);
    return first.year == now.year &&
        first.month == now.month &&
        first.day == now.day;
  }

  Widget _h1(String text, {double size = 29}) => Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: Text(
      text,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        fontSize: size,
        height: 1.16,
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
      ),
    ),
  );

  List<Widget> _page(bool review) => switch (_step) {
    0 => _habitStep(),
    1 => _timeStep(),
    2 => _proofStep(),
    3 => _stakeStep(),
    _ => _reviewPage(),
  };

  List<Widget> _habitStep() {
    final t = GlassTokens.of(context);
    final theme = Theme.of(context);
    return [
      _h1('What do you want to do?'),
      const FlowLabel('Habit name'),
      FlowCard(
        children: [
          TextField(
            controller: _name,
            focusNode: _nameFocus,
            autofocus: true,
            maxLength: 256,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _next(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: 'Walk for 10 minutes',
              hintStyle: TextStyle(color: t.muted, fontWeight: FontWeight.w400),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 19,
              ),
            ),
          ),
        ],
      ),
      Center(
        child: Semantics(
          button: true,
          child: Pressable(
            onTap: () async {
              final idea = await pickHabitIdea(context);
              if (idea == null || !mounted) return;
              _name.text = idea;
              setState(() => _error = null);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Show ideas',
                    style: TextStyle(fontSize: 15, color: t.muted),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded, size: 18, color: t.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _timeStep() {
    final offset = _draft.reminderOffset;
    return [
      _h1('When will you do it?'),
      const SizedBox(height: 25),
      FlowCard(
        children: [
          FlowRow(
            tile: const FlowTile(Icons.task_alt_rounded),
            title: 'Repeat',
            value: _draft.daysLabel,
            onTap: _pickRepeat,
          ),
        ],
      ),
      const SizedBox(height: 17),
      FlowCard(
        children: [
          FlowRow(
            tile: const FlowTile(Icons.schedule_rounded),
            title: 'Habit time',
            value: _draft.habitTime?.format(context) ?? 'Anytime',
            onTap: _pickHabitTime,
          ),
        ],
      ),
      const FlowText('You can check in any time that day, up to midnight.'),
      const SizedBox(height: 17),
      FlowCard(
        children: [
          FlowRow(
            tile: const FlowTile(
              Icons.notifications_none_rounded,
              color: tileAmber,
            ),
            title: 'Reminder',
            subtitle: offset != null && offset > 0 ? offsetLabel(offset) : null,
            value: _draft.reminder?.format(context) ?? 'Off',
            onTap: _pickReminder,
          ),
        ],
      ),
    ];
  }

  List<Widget> _proofStep() {
    final t = GlassTokens.of(context);
    final strava = _draft.strava;
    Widget? stravaEnd;
    String? stravaValue;
    if (_strava == _Strava.loading) {
      stravaEnd = SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: t.muted),
      );
    } else if (_strava == _Strava.error) {
      stravaValue = 'Try again';
    } else if (!_stravaAllowed) {
      stravaEnd = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline_rounded, size: 18, color: t.muted),
          const SizedBox(width: 4),
          Text(
            'Plans',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ],
      );
    } else {
      stravaValue = strava.isNotEmpty
          ? 'Change'
          : _stravaConnected
          ? 'Choose'
          : 'Connect';
    }
    return [
      _h1('How will you check in?'),
      const FlowText('Proof shows you did your habit.'),
      const SizedBox(height: 28),
      const FlowCard(
        children: [
          FlowRow(
            tile: FlowTile(Icons.task_alt_rounded),
            title: 'Manual check-in',
            subtitle: 'Tap Check in.',
            value: 'Always on',
          ),
        ],
      ),
      const FlowLabel('More ways to check in · Optional'),
      if (_strava != _Strava.hidden) ...[
        FlowCard(
          children: [
            FlowRow(
              tile: const FlowTile(
                Icons.directions_run_rounded,
                color: tileOrange,
              ),
              title: 'Strava',
              subtitle: strava.isNotEmpty
                  ? strava.map(sportTypeLabel).join(', ')
                  : !_stravaAllowed && _strava == _Strava.ready
                  ? 'Included with Pro and Ultimate.'
                  : 'Auto check-in',
              value: stravaValue,
              trailing: stravaEnd,
              semanticsLabel: !_stravaAllowed && _strava == _Strava.ready
                  ? 'Strava, locked. View plans'
                  : null,
              onTap: _strava == _Strava.loading ? null : _pickStrava,
            ),
          ],
        ),
        const SizedBox(height: 17),
      ],
      FlowCard(
        children: [
          FlowRow(
            tile: const FlowTile(Icons.nfc_rounded, color: tileViolet),
            title: 'NFC tag',
            subtitle: _draft.nfc
                ? 'Scan it after you create.'
                : 'Scan a sticker.',
            value: _draft.nfc ? 'Change' : 'Add',
            onTap: _pickNfc,
          ),
        ],
      ),
    ];
  }

  List<Widget> _stakeStep() => [
    _h1('What if you miss a day?'),
    const FlowText(
      'A stake is what happens if you miss. Choose either, both or neither.',
    ),
    const SizedBox(height: 28),
    FlowCard(
      children: [
        FlowRow(
          tile: const FlowTile(Icons.favorite_border_rounded),
          title: 'Give to charity',
          subtitle: _draft.staked
              ? '${usd(_draft.stakeCents)} to ${_draft.charityName ?? 'a charity'}'
              : 'Pay per missed day.',
          value: _draft.staked ? 'Change' : 'Add',
          onTap: _pickMoney,
        ),
      ],
    ),
    const SizedBox(height: 17),
    FlowCard(
      children: [
        FlowRow(
          tile: const FlowTile(Icons.group_outlined, color: tileBlue),
          title: 'Tell my friends',
          subtitle: _draft.friends.isNotEmpty
              ? _draft.friends.map((f) => f.username).join(', ')
              : 'Send a missed day alert.',
          value: _draft.friends.isNotEmpty ? 'Change' : 'Add',
          onTap: _pickFriends,
        ),
      ],
    ),
    const FlowText(
      'If you haven’t checked in by midnight, the day counts as missed.',
    ),
  ];

  List<Widget> _reviewPage() {
    final now = _now();
    final first = _draft.firstDay(now);
    final stake = _draft.stakeLabel;
    final t = GlassTokens.of(context);
    Widget edit(int step, Widget tile, String title, [String? subtitle]) =>
        FlowRow(
          compact: true,
          tile: tile,
          title: title,
          subtitle: subtitle,
          semanticsLabel: 'Change ${_steps[step].toLowerCase()}',
          trailing: Icon(Icons.edit_outlined, size: 18, color: t.muted),
          onTap: () => _edit(step),
        );
    return [
      _h1('Review your habit', size: 25),
      const SizedBox(height: 17),
      FlowCard(
        children: [
          edit(
            0,
            FlowTile(habitIcon(_draft.name, _draft.nfc ? 'nfc' : null)),
            _name.text.trim(),
          ),
          edit(
            1,
            const FlowTile(Icons.schedule_rounded),
            '${_draft.daysLabel} · '
            '${_draft.habitTime?.format(context) ?? 'Anytime'}',
            _draft.reminder == null
                ? 'No reminder'
                : 'Reminder at ${_draft.reminder!.format(context)}',
          ),
          edit(
            2,
            const FlowTile(Icons.task_alt_rounded),
            _draft.proofLabel(sportTypeLabel),
          ),
          edit(
            3,
            const FlowTile(Icons.favorite_border_rounded),
            stake == null ? 'No stake' : 'If you miss',
            stake ?? 'No charge or friend alerts.',
          ),
        ],
      ),
      FlowText(
        'Starts ${_todayCounts ? 'today, ' : ''}${shortDate(first)} · '
        'Midnight in ${zoneCity(_zone)}',
      ),
      if (_todayCounts && !_draft.staked)
        const FlowText('Today counts, even if the planned time has passed.'),
    ];
  }
}

/// The late-night notice above Create habit when today counts and money is
/// at stake: gold text in a gold-edged card, as in mockup v3.
class _LateNotice extends StatelessWidget {
  final String text;
  const _LateNotice({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final gold = dark ? const Color(0xFFFBBF24) : const Color(0xFF854D0E);
    final bg = dark ? const Color(0xFF0A0A0A) : const Color(0xFFF2F2F7);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Color.alphaBlend(gold.withValues(alpha: 0.10), bg),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: gold.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: gold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'If you haven’t checked in by midnight, the day counts as '
              'missed.',
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 4 segment progress bar under the header.
class _ProgressBar extends StatelessWidget {
  final int step;
  const _ProgressBar({required this.step});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Semantics(
      label: 'Step ${step + 1} of 4',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: GlassMotion.of(context, GlassMotion.fast),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? t.accent : t.separator,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Manage habits from the limit: each active habit opens its editor, where
/// it can be paused.
class _ActiveHabitsPage extends StatefulWidget {
  const _ActiveHabitsPage();

  @override
  State<_ActiveHabitsPage> createState() => _ActiveHabitsPageState();
}

class _ActiveHabitsPageState extends State<_ActiveHabitsPage> {
  List<(String, String)>? _habits;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<SessionController>();
    final uid = session.userId;
    if (uid == null) return;
    final res = await session.habits.overview(uid);
    if (!mounted) return;
    setState(() {
      _habits = switch (res) {
        Ok(:final value) => [
          for (final h in value.habits ?? const [])
            if (h.enabled && h.id != null) (h.id!, h.name ?? 'Habit'),
        ],
        Err() => const [],
      };
    });
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Active habits',
    children: [
      const GlassFooter('Open a habit to pause it. Pausing ends its streak.'),
      const SizedBox(height: 12),
      if (_habits case final habits?)
        GlassSection(
          children: [
            for (final (id, name) in habits)
              GlassRow(
                title: name,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (_) => HabitEditorView(habitId: id),
                    ),
                  );
                  if (mounted) _load();
                },
              ),
          ],
        ),
    ],
  );
}
