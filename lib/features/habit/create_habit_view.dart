import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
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
import '../../generated/zinc/models/habit_overview_habit_res.dart';
import '../../services/notification_service.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import '../friends/friend_relation.dart';
import '../nfc/link_tag_flow.dart';
import '../nfc/tag_scanner.dart';
import '../payment/consent_service.dart';
import '../charity/charity_finder.dart';
import '../charity/charity_search.dart';
import '../strava/activity_chooser.dart';
import '../strava/strava_activities.dart';
import '../strava/strava_settings.dart';
import '../strava/strava_view.dart';
import '../subscription/subscription_view.dart';
import '../subscription/tier.dart';
import 'flow_widgets.dart';
import 'habit_draft.dart';
import 'habit_picture.dart';
import 'habit_picture_picker.dart';
import 'habit_editor_view.dart';

const _labels = ['Habit', 'Schedule', 'Check-in', 'Charity', 'Friends'];
const _review = 5;
const _done = 6;
const _presetTime = TimeOfDay(hour: 9, minute: 0);

enum _Strava { loading, hidden, ready, error }

/// What the NFC section shows besides a found sticker.
enum _Tag { start, later, used, locked, data, error }

/// How the sticker link went at Create.
enum _Link { none, linked, failed, otherAccount }

/// New habit, Option A (Guided): 5 steps (habit, schedule, check-in, charity,
/// friends), a review and Habit created. Every choice is made on its step;
/// only system sheets open (NFC, card, Strava, plans, share). Edit stays in
/// [HabitEditorView]. Pops `true` once the habit exists, so Today reloads.
class CreateHabitView extends StatefulWidget {
  const CreateHabitView({super.key});

  /// Asks for notification access; true when reminders can show.
  @visibleForTesting
  static Future<bool> Function() askNotifications =
      NotificationService.instance.requestPermission;

  /// The wall clock, for the first day and the time left today.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// The NFC reader.
  @visibleForTesting
  static TagScanner tags = const TagScanner();

  @override
  State<CreateHabitView> createState() => _CreateHabitViewState();
}

class _CreateHabitViewState extends State<CreateHabitView>
    with WidgetsBindingObserver {
  final _draft = HabitDraft();
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _amount = TextEditingController();
  final _scroll = ScrollController();

  int _step = 0;

  /// Opened from the review: Back and the button return straight there.
  bool _editing = false;
  String _nameBefore = '';
  String? _nameError;

  /// The red line above the button.
  String? _notice;
  bool _discard = false;
  (int, int)? _limit;
  bool _creating = false;
  bool _saveError = false;
  Timer? _tick;

  bool _customTime = false;
  bool _customReminder = false;
  bool _blocked = false;
  bool _badTime = false;

  NfcState? _nfc;
  _Tag _tag = _Tag.start;
  bool _scanning = false;
  int _scanGen = 0;
  TagScan? _pending;

  _Strava _strava = _Strava.loading;
  String? _tier;
  String? _stravaMinTier;
  bool _stravaConnected = false;
  bool _activitiesOpen = true; // Activities that count, on Check-in
  List<String> _sportOptions = const [];
  bool _plansOpen = false;

  bool _changingCharity = false;
  bool _charityFolded = false;
  late final _charitySearch = CharitySearch(
    charities: _session.charities,
    causeRepository: _session.causes,
    savedId: _session.config?.defaultCharityId,
  );

  List<FriendRes>? _friends;
  bool _invited = false;

  String? _habitId;
  String? _versionId;
  _Link _link = _Link.none;
  final _setupFailed = <String>[];
  bool _checkedIn = false;

  /// Active habits seen at the last limit check, so an unknown create
  /// result can find the habit it made.
  Set<String> _activeIds = {};

  SessionController get _session => context.read<SessionController>();
  String get _zone => _session.config?.timezone ?? 'UTC';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _name.addListener(() {
      if (_draft.name == _name.text) return;
      // The picture's suggestion follows the name as it's typed.
      setState(() {
        _draft.name = _name.text;
        _nameError = null;
      });
    });
    _loadStrava();
    _loadNfc();
    _charitySearch.start();
    _loadFriends();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkLimit());
    // The review counts down to midnight when today counts.
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _step == _review) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _charitySearch.dispose();
    _name.dispose();
    _nameFocus.dispose();
    _amount.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Back from Settings: NFC may be on now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadNfc();
  }

  Future<void> _loadNfc() async {
    final s = await CreateHabitView.tags.state();
    if (mounted) setState(() => _nfc = s);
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

  Future<void> _loadFriends() async {
    final uid = _session.userId;
    if (uid == null) return;
    final res = await FriendRepository(
      _session.auth.makeApiClient(),
    ).friends(uid);
    if (!mounted) return;
    setState(() {
      _friends = switch (res) {
        Ok(:final value) => value,
        Err() => const [],
      };
    });
  }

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

  bool get _todayCounts {
    final now = _now();
    final first = _draft.firstDay(now);
    return first.year == now.year &&
        first.month == now.month &&
        first.day == now.day;
  }

  String _clock(TimeOfDay t) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        t,
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );

  // ---- Limits --------------------------------------------------------------

  /// Checks the plan's active habit limit with live values. False, after
  /// showing the limit page, when the user is at it. Unknown counts never
  /// block: zinc still enforces the limit on create.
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
    setState(() => _limit = (active.length, max));
    return false;
  }

  Future<void> _openLimit(bool plans) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            plans ? const SubscriptionView() : const _ActiveHabitsPage(),
      ),
    );
    if (!mounted) return;
    setState(() => _limit = null);
    _loadStrava();
    await _checkLimit();
  }

  // ---- Navigation ----------------------------------------------------------

  /// The current step's problem, or null.
  String? _invalid() => switch (_step) {
    0 when _name.text.trim().isEmpty => 'Give your habit a name.',
    1 when _draft.days.isEmpty => 'Pick at least 1 day.',
    1 when _badTime => 'Enter a valid hour and minute.',
    2 when _scanning => 'Wait for the tag.',
    3 when _draft.charityId != null && !_draft.staked =>
      'Enter US\$0.01 to US\$10,000.',
    _ => null,
  };

  void _go(int step) {
    setState(() {
      _step = step;
      _editing = false;
      _notice = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    if (_step == _done) {
      Navigator.of(context).pop(true);
      return;
    }
    if (_step == _review) {
      _submit();
      return;
    }
    final issue = _invalid();
    if (issue != null) {
      if (_step == 0) {
        setState(() => _nameError = issue);
        _nameFocus.requestFocus();
        SemanticsService.sendAnnouncement(
          View.of(context),
          issue,
          Directionality.of(context),
        );
      } else {
        setState(() => _notice = issue);
      }
      return;
    }
    _name.text = _name.text.trim();
    FocusScope.of(context).unfocus();
    _go(_editing ? _review : _step + 1);
  }

  void _edit(int step) {
    _nameBefore = _name.text;
    setState(() {
      _step = step;
      _editing = true;
      _notice = null;
      _saveError = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _back() {
    if (_creating) return;
    if (_discard) return setState(() => _discard = false);
    if (_limit != null) return setState(() => _limit = null);
    if (_step == _done) {
      Navigator.of(context).pop(true);
      return;
    }
    if (_scanning) _cancelScan();
    FocusScope.of(context).unfocus();
    if (_editing) {
      // An incomplete change keeps the last valid answer.
      if (_name.text.trim().isEmpty) _name.text = _nameBefore;
      if (_draft.charityId != null && !_draft.staked) _removeMoney();
      _go(_review);
    } else if (_step > 0) {
      _go(_step - 1);
    } else {
      _close();
    }
  }

  void _close() {
    if (_creating) return;
    if (_step == _done) {
      Navigator.of(context).pop(true);
      return;
    }
    if (!_draft.dirty) {
      Navigator.of(context).pop();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _discard = true);
  }

  // ---- Schedule ------------------------------------------------------------

  void _setHabitTime(TimeOfDay? time) {
    final cleared = _draft.setHabitTime(time);
    setState(() => _notice = cleared);
  }

  /// Reminders ask for notification access; blocked shows Open settings.
  Future<void> _setReminder({int? offset, TimeOfDay? at}) async {
    setState(() {
      if (offset != null) {
        _customReminder = false;
        _draft.setReminderOffset(offset);
      } else {
        _customReminder = true;
        _draft.setCustomReminder(at);
      }
      _notice = null;
    });
    if (!await CreateHabitView.askNotifications() && mounted) {
      setState(() => _blocked = true);
    }
  }

  Future<void> _openNotificationSettings() async {
    setState(() => _blocked = false);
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
  }

  // ---- Check-in ------------------------------------------------------------

  Future<void> _scan({bool overwrite = false}) async {
    final gen = ++_scanGen;
    setState(() {
      _scanning = true;
      _notice = null;
      _pending = null;
    });
    final scan = await CreateHabitView.tags.scan(
      _session,
      overwrite: overwrite,
    );
    if (!mounted || gen != _scanGen) return;
    setState(() {
      _scanning = false;
      switch (scan.kind) {
        case TagScanKind.found:
          _draft.tagId = scan.tagId;
          _draft.tagWritten = _draft.tagWritten || scan.written;
          _draft.tagMovesFrom = null;
          _tag = _Tag.start;
        case TagScanKind.used:
          _pending = scan;
          _tag = _Tag.used;
        case TagScanKind.locked:
          _tag = _Tag.locked;
        case TagScanKind.data:
          _tag = _Tag.data;
        case TagScanKind.error:
          _tag = _Tag.error;
      }
    });
  }

  void _cancelScan() {
    _scanGen++;
    setState(() {
      _scanning = false;
      _tag = _Tag.later;
    });
  }

  void _moveHere() => setState(() {
    _draft.tagId = _pending?.tagId;
    _draft.tagMovesFrom = _pending?.usedBy;
    _pending = null;
    _tag = _Tag.start;
  });

  void _removeTag() => setState(() {
    _draft.tagId = null;
    _draft.tagMovesFrom = null;
    _tag = _Tag.later;
  });

  Future<void> _connectStrava() async {
    if (_strava == _Strava.error) return _loadStrava();
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const StravaView()));
    if (mounted) await _loadStrava();
  }

  Future<void> _openPlans() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SubscriptionView()));
    if (mounted) await _loadStrava();
  }

  // ---- Charity -------------------------------------------------------------

  void _pickCharity(CharityPrincipalRes c) {
    setState(() {
      _draft.charityId = c.id;
      _draft.charityName = c.name;
      _changingCharity = false;
    });
  }

  void _typedAmount(String text) {
    if (text.isEmpty) {
      setState(() {
        _draft.stakeCents = 0;
        _notice = null;
      });
      return;
    }
    final cents = centsOf(text);
    if (cents == null || cents > maxStakeCents) {
      final keep = _draft.stakeCents == 0 ? '' : _amountText(_draft.stakeCents);
      _amount.value = TextEditingValue(
        text: keep,
        selection: TextSelection.collapsed(offset: keep.length),
      );
      setState(() => _notice = 'Use up to US\$10,000 and 2 decimal places.');
      return;
    }
    setState(() {
      _draft.stakeCents = cents;
      _notice = null;
    });
  }

  static String _amountText(int cents) => cents % 100 == 0
      ? '${cents ~/ 100}'
      : '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

  void _setAmount(int dollars) {
    _amount.text = '$dollars';
    setState(() {
      _draft.stakeCents = dollars * 100;
      _notice = null;
    });
  }

  void _removeMoney() => setState(() {
    _draft.charityId = null;
    _draft.charityName = null;
    _draft.stakeCents = 0;
    _amount.clear();
    _notice = null;
  });

  // ---- Friends -------------------------------------------------------------

  void _toggleFriend(FriendRes f) {
    final on = _draft.friends.any((x) => x.userId == f.userId);
    if (!on && _draft.friends.length >= FriendStakeRepository.maxWatchers) {
      setState(
        () => _notice =
            'Pick up to ${FriendStakeRepository.maxWatchers} friends.',
      );
      return;
    }
    setState(() {
      _draft.friends = on
          ? [..._draft.friends.where((x) => x.userId != f.userId)]
          : [..._draft.friends, f];
      _notice = null;
    });
  }

  Future<void> _invite() async {
    final uid = _session.userId;
    if (uid == null) return;
    final res = await FriendRepository(
      _session.auth.makeApiClient(),
    ).createInvite(uid);
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        setState(() => _invited = true);
        await SharePlus.instance.share(
          ShareParams(text: 'Be my LazyTax friend: ${inviteLink(value.code)}'),
        );
      case Err(:final problem):
        setState(() => _notice = problem.displayMessage);
    }
  }

  // ---- Create --------------------------------------------------------------

  Future<void> _submit() async {
    if (_creating) return;
    final uid = _session.userId;
    if (uid == null) return;
    setState(() {
      _creating = true;
      _notice = null;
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
        setState(() => _notice = problem.displayMessage);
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
        pictureKey: _picture.shown,
      ),
    );
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        _versionId = value.id;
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
          if (made != null) return _finish(uid, made.$1, version: made.$2);
        }
        setState(() {
          _creating = false;
          _saveError = true;
          _notice = 'Couldn’t create your habit. Your answers are safe.';
        });
    }
  }

  Future<(String, String?)?> _findCreated(String uid, String name) async {
    final res = await _session.habits.overview(uid);
    if (res case Ok(:final value)) {
      for (final h in value.habits ?? const <HabitOverviewHabitRes>[]) {
        if (h.name == name && h.id != null && !_activeIds.contains(h.id)) {
          return (h.id!, h.version.id);
        }
      }
    }
    return null;
  }

  /// After Create: friends, Strava and the sticker. A failure is named on
  /// Habit created; the habit, manual check-in and the stake still work.
  Future<void> _finish(String uid, String habitId, {String? version}) async {
    _versionId ??= version;
    if (_draft.staked && _draft.charityId != null) {
      await _session.rememberFirstCharity(_draft.charityId!);
    }
    final api = _session.auth.makeApiClient();
    if (_draft.friends.isNotEmpty) {
      final res = await FriendStakeRepository(
        api,
      ).set(uid, habitId, [for (final f in _draft.friends) f.userId]);
      if (res case Err()) {
        _setupFailed.add('Your friends weren’t added. Add them in Edit.');
      }
    }
    if (_draft.strava.isNotEmpty) {
      final res = await ProofRepository(api).bind(
        uid,
        habitId,
        pluginKey: stravaPluginKey,
        settings: encodeStravaSettings(_draft.strava),
      );
      if (res case Err()) {
        _setupFailed.add('Strava didn’t connect. Connect it in Edit.');
      }
    }
    var link = _Link.none;
    if (_draft.tagId case final tag?) {
      link = switch (await _session.nfcTags.link(uid, tag, habitId)) {
        Ok() => _Link.linked,
        Err(:final problem) when problem.status == 409 => _Link.otherAccount,
        Err() => _Link.failed,
      };
    }
    if (!mounted) return;
    setState(() {
      _creating = false;
      _habitId = habitId;
      _link = link;
      _step = _done;
      _editing = false;
      _notice = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _relink() async {
    final id = _habitId;
    if (id == null) return;
    final ok = await runLinkTagFlow(
      context,
      habitId: id,
      habitName: _name.text.trim(),
    );
    if (mounted && ok) setState(() => _link = _Link.linked);
  }

  Future<void> _checkIn({bool tag = false}) async {
    final uid = _session.userId;
    final version = _versionId;
    if (uid == null || version == null) return;
    if (tag) {
      final read = await CreateHabitView.tags.read();
      if (!mounted) return;
      if (read != _draft.tagId) {
        setState(() => _notice = 'That isn’t this habit’s sticker.');
        return;
      }
    }
    HapticFeedback.mediumImpact();
    final res = await _session.executions.complete(uid, version);
    if (!mounted) return;
    setState(() {
      switch (res) {
        case Ok():
          _checkedIn = true;
          _notice = null;
        case Err(:final problem):
          _notice = problem.displayMessage;
      }
    });
  }

  // ---- Build ---------------------------------------------------------------

  bool get _special => _limit != null;

  @override
  Widget build(BuildContext context) {
    context.watch<SessionController>();
    final cupertino = isCupertino(context);
    final w = MediaQuery.sizeOf(context).width;
    final pad = w <= 360 ? 13.0 : 18.0;
    final untouched =
        _step == 0 && !_editing && !_draft.dirty && !_special && !_discard;
    return PopScope(
      // iOS: swiping the sheet down asks to discard once there are answers.
      // Android: Back goes back 1 step, and asks on step 1.
      canPop: _step == _done || (cupertino ? !_draft.dirty : untouched),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        cupertino && _step != _done && !_special && !_discard
            ? _close()
            : _back();
      },
      child: AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: DefaultTextStyle.merge(
            style: const TextStyle(letterSpacing: -0.2),
            child: Stack(
              children: [
                // The draft stays in view under the discard panel, but
                // nothing behind it takes a tap, focus or a screen reader.
                ExcludeFocus(
                  excluding: _discard,
                  child: ExcludeSemantics(
                    excluding: _discard,
                    child: AbsorbPointer(
                      absorbing: _discard,
                      child: _form(cupertino, pad),
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: GlassMotion.of(context, GlassMotion.fast),
                  switchInCurve: GlassMotion.curve,
                  child: _discard ? _discardPanel() : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(bool cupertino, double pad) => Column(
    children: [
      _header(cupertino),
      if (!_special && _step < _review && !_editing)
        StepBar(count: _labels.length, at: _step),
      Expanded(
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
          children: [
            if (!_special && _step < _review)
              Text(
                _editing
                    ? 'Edit ${_labels[_step]}'
                    : '${_step + 1} of ${_labels.length} · '
                          '${_labels[_step]}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: FlowInk.of(context).muted,
                ),
              ),
            ..._page(),
          ],
        ),
      ),
      _footer(),
    ],
  );

  Widget _header(bool cupertino) {
    final ink = FlowInk.of(context);
    final done = _step == _done;
    final title = Text(
      done ? 'Today' : 'New habit',
      maxLines: 1,
      style: TextStyle(
        fontSize: cupertino ? 17 : 20,
        fontWeight: cupertino ? FontWeight.w600 : FontWeight.w500,
      ),
    );
    final back = done
        ? const SizedBox(width: 44, height: 44)
        : Semantics(
            button: true,
            label: 'Back',
            excludeSemantics: true,
            child: Pressable(
              onTap: _back,
              child: Container(
                width: 44,
                height: 44,
                decoration: cupertino
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        color: ink.glass,
                        border: Border.all(color: ink.line),
                      )
                    : null,
                child: Icon(
                  cupertino
                      ? Icons.chevron_left_rounded
                      : Icons.arrow_back_rounded,
                  size: cupertino ? 26 : 24,
                ),
              ),
            ),
          );
    final close = done
        ? const SizedBox(width: 44)
        : Semantics(
            button: true,
            label: 'Close',
            excludeSemantics: true,
            child: Pressable(
              onTap: _close,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.close_rounded, size: 23),
              ),
            ),
          );
    return GestureDetector(
      // Swipe down on the header closes, asking first when needed.
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) > 300 && !done) _close();
      },
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (cupertino) title,
                Row(
                  children: [
                    back,
                    if (!cupertino) ...[
                      const SizedBox(width: 10),
                      Expanded(child: title),
                    ] else
                      const Spacer(),
                    close,
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer() {
    final ink = FlowInk.of(context);
    final review = _step == _review && !_special;
    final needsCard = _draft.staked && !_session.hasPaymentConsent;
    final label = _step == _done
        ? 'Done'
        : review
        ? _saveError
              ? 'Try again'
              : needsCard
              ? 'Set up card'
              : 'Create habit'
        : _editing
        ? 'Back to review'
        : 'Next';
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: ink.line)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x0010101A), Color(0x0C10101A)],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 15),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 16, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_notice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _notice!,
                      style: TextStyle(fontSize: 14, color: ink.red),
                    ),
                  ),
                ),
              if (review && _draft.staked) ...[
                Text(
                  '${cash(_draft.stakeCents)} to '
                  '${_draft.charityName ?? 'your charity'} per miss',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 3, 0, 8),
                  child: Text(
                    'Nothing is charged now.',
                    style: TextStyle(fontSize: 14, color: ink.muted),
                  ),
                ),
              ],
              if (!_special)
                CtaButton(
                  label,
                  busy: _creating,
                  onTap: _scanning || (_step == 1 && _badTime) ? null : _next,
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _page() {
    if (_limit case final l?) return _limitPage(l.$1, l.$2);
    return switch (_step) {
      0 => _namePage(),
      1 => _schedulePage(),
      2 => _checkInPage(),
      3 => _charityPage(),
      4 => _friendsPage(),
      _review => _reviewPage(),
      _ => _donePage(),
    };
  }

  /// Option A: a dim layer over the draft and a glass panel at the bottom.
  /// Keep editing comes first; Discard is the red one below it.
  Widget _discardPanel() {
    final ink = FlowInk.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      key: const ValueKey('discard'),
      children: [
        Positioned.fill(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
            child: const ModalBarrier(
              color: Color(0x55101018),
              dismissible: false,
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            minimum: const EdgeInsets.all(10),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: GlassMotion.of(context, GlassMotion.fast),
              curve: GlassMotion.curve,
              builder: (context, t, child) => Opacity(
                opacity: 1 - t * 0.7,
                child: Transform.translate(
                  offset: Offset(0, 12 * t),
                  child: child,
                ),
              ),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'Discard this habit?',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xF5242427)
                            : const Color(0xDCFFFFFF),
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x11000000),
                            blurRadius: 32,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: const Text(
                              'Discard this habit?',
                              style: TextStyle(
                                fontSize: 24,
                                height: 1.2,
                                letterSpacing: -0.4,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
                            child: Text(
                              'Your answers will be lost.'
                              '${_draft.tagWritten ? ' Your sticker stays set '
                                        'up. You can link it to another '
                                        'habit later.' : ''}',
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.42,
                                color: ink.muted,
                              ),
                            ),
                          ),
                          CtaButton(
                            'Keep editing',
                            onTap: () => setState(() => _discard = false),
                          ),
                          const SizedBox(height: 9),
                          Semantics(
                            button: true,
                            label: 'Discard',
                            excludeSemantics: true,
                            child: Pressable(
                              onTap: () => Navigator.of(context).pop(),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Discard',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: ink.red,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _limitPage(int active, int max) => [
    const Stamp(Icons.lock_outline_rounded),
    const GuidedTitle('Habit limit'),
    GuidedText('You have $active of $max active habits. Pause one or upgrade.'),
    const GuidedText('Your draft is safe. Pausing ends that habit’s streak.'),
    HeroButton('Manage habits', onTap: () => _openLimit(false)),
    HeroButton('View plans', onTap: () => _openLimit(true)),
    LinkButton('Back to draft', onTap: () => setState(() => _limit = null)),
  ];

  List<Widget> _namePage() {
    return [
      if (!_editing) const Stamp(Icons.task_alt_rounded),
      const GuidedTitle('What do you want to do?'),
      HabitPicturePicker(
        choice: _picture,
        error: _nameError,
        onPick: (key) => setState(() => _draft.picture = key),
        onUseSuggestion: () => setState(() => _draft.picture = null),
        field: GuidedField(
          controller: _name,
          focusNode: _nameFocus,
          autofocus: true,
          label: 'Habit name',
          hint: 'Walk for 10 minutes',
          maxLength: 256,
          capitalization: TextCapitalization.sentences,
          action: TextInputAction.next,
          onSubmitted: (_) => _next(),
        ),
      ),
    ];
  }

  HabitPictureChoice get _picture =>
      HabitPictureChoice(name: _name.text, picked: _draft.picture);

  List<Widget> _schedulePage() {
    final ink = FlowInk.of(context);
    const sets = {
      'Weekdays': {'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'},
      'Weekends': {'Saturday', 'Sunday'},
      'Daily': {
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      },
    };
    bool same(Set<String> a) =>
        a.length == _draft.days.length && _draft.days.containsAll(a);
    final time = _draft.habitTime;
    final reminderOff = _draft.reminder == null && !_customReminder;
    return [
      const GuidedTitle('When will you do it?'),
      PickRow([
        for (final MapEntry(:key, :value) in sets.entries)
          Pick(
            key,
            expand: true,
            selected: same(value),
            onTap: () => setState(() {
              _draft.days = {...value};
              _notice = null;
            }),
          ),
      ]),
      _Week(
        days: _draft.days,
        onTap: (day) => setState(() {
          _draft.days = _draft.days.contains(day)
              ? ({..._draft.days}..remove(day))
              : {..._draft.days, day};
          _notice = null;
        }),
      ),
      const GuidedLabel('Habit time'),
      PickRow([
        Pick(
          'Anytime',
          expand: true,
          selected: time == null,
          onTap: () {
            setState(() => _customTime = false);
            _setHabitTime(null);
          },
        ),
        Pick(
          _clock(_presetTime),
          expand: true,
          selected: !_customTime && time == _presetTime,
          onTap: () {
            setState(() => _customTime = false);
            _setHabitTime(_presetTime);
          },
        ),
        Pick(
          'Custom',
          expand: true,
          selected: _customTime,
          onTap: () {
            setState(() => _customTime = true);
            _setHabitTime(time ?? _presetTime);
          },
        ),
      ]),
      if (_customTime)
        _InlineTime(
          key: const ValueKey('habit-time'),
          title: 'Habit time',
          value: time ?? _presetTime,
          onChanged: _setHabitTime,
          onValid: (ok) => setState(() => _badTime = !ok),
        ),
      const GuidedText('You can check in any time that day, up to midnight.'),
      const GuidedLabel('Reminder time'),
      if (_blocked) ...[
        const GuidedText('Reminders are off. Allow notifications in Settings.'),
        HeroButton('Open settings', onTap: _openNotificationSettings),
        LinkButton(
          'Continue without reminders',
          onTap: () => setState(() {
            _blocked = false;
            _customReminder = false;
            _draft.setCustomReminder(null);
          }),
        ),
      ] else ...[
        PickWrap([
          Pick(
            'Off',
            selected: reminderOff,
            onTap: () => setState(() {
              _customReminder = false;
              _draft.setCustomReminder(null);
            }),
          ),
          if (time != null)
            for (final o in offsetsFor(time))
              Pick(
                offsetLabel(o),
                selected: !_customReminder && _draft.reminderOffset == o,
                onTap: () => _setReminder(offset: o),
              ),
          Pick(
            'Custom',
            selected: _customReminder,
            onTap: () => _setReminder(at: _draft.reminder ?? _presetTime),
          ),
        ]),
        if (_customReminder)
          _InlineTime(
            key: const ValueKey('reminder-time'),
            title: 'Reminder time',
            value: _draft.reminder ?? _presetTime,
            onChanged: (t) => setState(() => _draft.setCustomReminder(t)),
            onValid: (ok) => setState(() => _badTime = !ok),
          ),
      ],
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          '${_draft.reminder == null || _blocked ? '' : 'Reminder at ${_clock(_draft.reminder!)} · '}'
          '${zoneCity(_zone)} time',
          style: TextStyle(fontSize: 14, color: ink.muted),
        ),
      ),
    ];
  }

  List<Widget> _checkInPage() => [
    const GuidedTitle('How will you check in?'),
    const GuidedText('You can always tap Check in on Today.'),
    if (_nfc == NfcState.on || _nfc == NfcState.off) _tagBlock(),
    if (_strava != _Strava.hidden) ...[
      const GuidedLabel('Strava'),
      const GuidedText('A recorded activity can check you in.'),
      ..._stravaBlock(),
    ],
  ];

  Widget _tagBlock() {
    final ink = FlowInk.of(context);
    const warning = GuidedText(
      'Blank stickers are set up permanently. This can’t be undone.',
    );
    final scan = HeroButton(
      'Scan your tag now',
      icon: Icons.nfc_rounded,
      onTap: _scan,
    );
    final another = HeroButton('Use another sticker', onTap: _scan);
    final skip = LinkButton(
      'Skip, link it later',
      onTap: () => setState(() => _tag = _Tag.later),
    );
    final List<Widget> body;
    if (_nfc == NfcState.off) {
      body = [
        const GuidedText('NFC is off. Turn it on in Settings to scan.'),
        HeroButton(
          'Open NFC settings',
          onTap: CreateHabitView.tags.openSettings,
        ),
        skip,
      ];
    } else if (_scanning) {
      body = [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: ink.accent,
                  backgroundColor: ink.line,
                ),
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Hold your phone near the sticker.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        LinkButton('Cancel scan', onTap: _cancelScan),
      ];
    } else if (_draft.tagId != null) {
      body = [
        const Padding(
          padding: EdgeInsets.only(top: 18),
          child: Text(
            'Tag found',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
        ),
        GuidedText(
          '${_draft.tagWritten ? 'Sticker set up. ' : ''}'
          '${_draft.tagMovesFrom != null ? 'It will move from “${_draft.tagMovesFrom}” when you create this habit.' : 'We’ll link it when you create this habit.'}',
        ),
        LinkButton('Remove tag', onTap: _removeTag),
      ];
    } else {
      body = switch (_tag) {
        _Tag.used => [
          GuidedText(
            'This sticker checks in “${_pending?.usedBy}”. Move it to this '
            'habit when you save?',
          ),
          HeroButton('Move here', onTap: _moveHere),
          another,
        ],
        _Tag.locked => [
          const GuidedText(
            'Another app locked this sticker. It can’t be changed.',
          ),
          another,
        ],
        _Tag.data => [
          const GuidedText(
            'This sticker has other data. Replacing it erases the data and '
            'locks the sticker forever.',
          ),
          HeroButton(
            'Erase and scan again',
            danger: true,
            onTap: () => _scan(overwrite: true),
          ),
          another,
        ],
        _Tag.error => [
          const GuidedText(
            'We couldn’t read that sticker. Hold your phone still and try '
            'again.',
          ),
          HeroButton('Try again', onTap: _scan),
        ],
        _Tag.later => [
          const GuidedText('You can link a sticker later in Edit.'),
          scan,
          warning,
        ],
        _Tag.start => [warning, scan, skip],
      };
    }
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: ink.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GuidedLabel('NFC tag'),
          const GuidedText('Tap your phone on a sticker to check in.'),
          ...body,
        ],
      ),
    );
  }

  List<Widget> _stravaBlock() {
    final ink = FlowInk.of(context);
    switch (_strava) {
      case _Strava.loading:
        return [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: ink.muted,
                ),
              ),
            ),
          ),
        ];
      case _Strava.error:
        return [HeroButton('Try again', onTap: _loadStrava)];
      case _Strava.hidden:
        return const [];
      case _Strava.ready:
    }
    if (!_stravaAllowed) {
      return _plansOpen
          ? [
              const GuidedText('Included with Pro and Ultimate.'),
              HeroButton('See Pro and Ultimate', onTap: _openPlans),
              LinkButton(
                'Keep Free',
                onTap: () => setState(() => _plansOpen = false),
              ),
            ]
          : [
              HeroButton(
                'View plans',
                icon: Icons.lock_outline_rounded,
                onTap: () => setState(() => _plansOpen = true),
              ),
            ];
    }
    if (!_stravaConnected) {
      return [
        HeroButton(
          'Connect Strava',
          icon: Icons.directions_run_rounded,
          onTap: _connectStrava,
        ),
      ];
    }
    if (!_activitiesOpen) {
      final picked = [
        for (final s in _sportOptions)
          if (_draft.strava.contains(s)) s,
      ];
      return [
        _FoldedChoice(
          title: 'Activities that count',
          subtitle: picked.isEmpty
              ? 'None'
              : picked.map(activityLabel).join(', '),
          onTap: () => setState(() => _activitiesOpen = true),
        ),
        const _Footnote(_stravaFootnote),
      ];
    }
    return [
      const Padding(
        padding: EdgeInsets.only(top: 16, bottom: 12),
        child: Text(
          'Activities that count',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      ActivityChooser(
        options: _sportOptions,
        selected: _draft.strava.toSet(),
        onRetry: _loadStrava,
        onChanged: (picked) => setState(() {
          _draft.strava = [
            for (final s in _sportOptions)
              if (picked.contains(s)) s,
          ];
        }),
        action: ChooserLink(
          'Done',
          onTap: () => setState(() => _activitiesOpen = false),
        ),
      ),
      const _Footnote(_stravaFootnote),
    ];
  }

  static const _stravaFootnote =
      'Any recorded length counts. Manual Strava entries don’t. You can '
      'still check in here.';

  List<Widget> _charityPage() {
    final chosen = _draft.charityId != null;
    // With no charity, the finder starts open; Cancel folds it.
    final finding = chosen ? _changingCharity : !_charityFolded;
    return [
      const GuidedTitle('Give to charity if you miss?'),
      const GuidedText(
        'If you haven’t checked in by midnight, the day counts as missed.',
      ),
      if (chosen && !finding)
        Row(
          children: [
            Expanded(
              child: Text(
                _draft.charityName ?? 'Your charity',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            LinkButton(
              'Change',
              onTap: () => setState(() => _changingCharity = true),
            ),
          ],
        ),
      if (!chosen && !finding)
        _FoldedChoice(
          icon: Icons.favorite_border_rounded,
          title: 'Find a charity',
          subtitle: '',
          onTap: () => setState(() => _charityFolded = false),
        ),
      if (finding) ...[
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Find a charity',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              // Keeps the charity and amount chosen before.
              ChooserLink(
                'Cancel',
                onTap: () => setState(() {
                  _changingCharity = false;
                  _charityFolded = true;
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        CharityFinder(search: _charitySearch, onPick: _pickCharity),
      ],
      if (chosen) ...[
        const GuidedLabel('Amount per missed day'),
        Row(
          children: [
            const Text(
              'US\$',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: GuidedField(
                controller: _amount,
                label: 'Amount in US dollars',
                hint: 'Enter amount',
                size: 27,
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: _typedAmount,
              ),
            ),
          ],
        ),
        PickRow([
          for (final d in const [1, 5, 10, 20])
            Pick(
              '\$$d',
              expand: true,
              selected: _draft.stakeCents == d * 100,
              onTap: () => _setAmount(d),
            ),
        ]),
        const GuidedText('US\$0.01 to US\$10,000'),
        LinkButton('Remove money', onTap: _removeMoney),
      ] else
        const _Footnote('Next skips this. No charge.'),
    ];
  }

  List<Widget> _friendsPage() {
    final friends = _friends;
    final picked = _draft.friends;
    return [
      const GuidedTitle('Tell friends if you miss?'),
      const GuidedText(
        'They’ll see the habit name and missed date in LazyTax. Your amount '
        'and workouts stay private.',
      ),
      const GuidedLabel('Accepted friends'),
      if (friends == null)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
        )
      else if (friends.isEmpty)
        const GuidedText('No friends yet. Add them in Edit once they accept.')
      else
        PickWrap(gap: 9, [
          for (final f in friends)
            Pick(
              f.username,
              selected: picked.any((x) => x.userId == f.userId),
              leading: _Face(f.username),
              onTap: () => _toggleFriend(f),
            ),
        ]),
      HeroButton(
        'Invite a friend',
        icon: Icons.add_rounded,
        soft: true,
        onTap: _invite,
      ),
      if (_invited)
        const GuidedText(
          'Invite link ready to share. Add them in Edit once they accept.',
        ),
      GuidedText(
        picked.isEmpty
            ? 'Next skips this. No alerts.'
            : 'Notify ${picked.map((f) => f.username).join(', ')} if you '
                  'miss by midnight.',
      ),
    ];
  }

  Widget _deadline() {
    final now = _now();
    final today = _todayCounts;
    final first = _draft.firstDay(now);
    final ink = FlowInk.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GuidedText(
          '${today ? 'Today counts' : 'Starts'} · ${dayDate(first)}\n'
          'Check in by midnight in ${zoneCity(_zone)}.',
        ),
        if (today && _draft.staked)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              leftToday(now),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ink.gold,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _reviewPage() {
    final ink = FlowInk.of(context);
    final time = _draft.habitTime;
    final rows = <(IconData, String, String?)>[
      (Icons.task_alt_rounded, _name.text.trim(), null),
      (
        Icons.schedule_rounded,
        '${_draft.daysLabel} · ${time == null ? 'Anytime' : _clock(time)}',
        _draft.reminder == null
            ? 'Reminder off'
            : 'Reminder at ${_clock(_draft.reminder!)}',
      ),
      (Icons.nfc_rounded, _draft.proofLabel(sportTypeLabel), null),
      (
        Icons.favorite_border_rounded,
        _draft.staked
            ? '${cash(_draft.stakeCents)} to ${_draft.charityName ?? 'your charity'}'
            : 'No charge',
        null,
      ),
      (
        Icons.group_outlined,
        _draft.friends.isEmpty
            ? 'No friend alerts'
            : 'Tell ${_draft.friends.map((f) => f.username).join(', ')} if missed',
        null,
      ),
    ];
    return [
      const GuidedTitle('Review your habit'),
      _deadline(),
      Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: ink.glass,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: ink.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, (icon, text, small)) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: ink.line),
              _ReviewRow(
                icon: icon,
                picture: i == 0 ? _picture.shown : null,
                text: text,
                small: small,
                semanticsLabel:
                    'Edit ${_labels[i]}: $text${small == null ? '' : ' $small'}',
                onTap: () => _edit(i),
              ),
            ],
          ],
        ),
      ),
      const GuidedText('A skip or freeze covers a missed day.'),
      if (_draft.staked && !_session.hasPaymentConsent)
        LinkButton('Remove money', onTap: _removeMoney),
    ];
  }

  List<Widget> _donePage() {
    final ink = FlowInk.of(context);
    final now = _now();
    final time = _draft.habitTime;
    final stake = _draft.staked
        ? ' Your ${cash(_draft.stakeCents)} stake still applies.'
        : '';
    return [
      const Stamp(Icons.task_alt_rounded),
      const GuidedTitle('Habit created', center: true),
      Text(
        _name.text.trim(),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      Center(
        child: GuidedText(
          '${_draft.daysLabel} · ${time == null ? 'Anytime' : _clock(time)}',
        ),
      ),
      if (_link == _Link.linked)
        Text(
          '✓ Tag linked',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w700, color: ink.icon),
        ),
      if (_link == _Link.failed) ...[
        GuidedText('Your tag didn’t link. Check in by hand.$stake'),
        HeroButton('Try linking again', onTap: _relink),
      ],
      if (_link == _Link.otherAccount) ...[
        GuidedText(
          'This sticker belongs to another account. Use another sticker in '
          'Edit. Check in by hand for now.$stake',
        ),
        HeroButton('Use another sticker', onTap: _relink),
      ],
      for (final f in _setupFailed) GuidedText(f),
      if (_todayCounts)
        if (_checkedIn)
          const GuidedText('✓ Checked in for today')
        else ...[
          if (_link == _Link.linked)
            HeroButton(
              'Scan tag',
              icon: Icons.nfc_rounded,
              onTap: () => _checkIn(tag: true),
            ),
          HeroButton(
            'Check in',
            icon: Icons.check_rounded,
            onTap: () => _checkIn(),
          ),
        ]
      else
        GuidedText('First check-in: ${dayDate(_draft.firstDay(now))}'),
    ];
  }

  static String? _wire(TimeOfDay? t, {bool seconds = false}) {
    if (t == null) return null;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}${seconds ? ':00' : ''}';
  }
}

/// The 7 days as circles, 44pt each. On a 320pt phone the row reaches into
/// the side margins so no circle shrinks below 44pt.
class _Week extends StatelessWidget {
  final Set<String> days;
  final ValueChanged<String> onTap;
  const _Week({required this.days, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const minWidth = 7 * 44.0 + 6;
    return LayoutBuilder(
      builder: (context, c) {
        final row = Row(
          children: [
            for (final (i, (key, short)) in weekDays.indexed) ...[
              if (i > 0) const SizedBox(width: 1),
              Expanded(
                child: Pick(
                  short[0],
                  round: true,
                  semanticsLabel: key,
                  selected: days.contains(key),
                  onTap: () => onTap(key),
                ),
              ),
            ],
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: c.maxWidth >= minWidth
              ? row
              : SizedBox(
                  height: 44,
                  child: OverflowBox(
                    minWidth: minWidth,
                    maxWidth: minWidth,
                    child: row,
                  ),
                ),
        );
      },
    );
  }
}

/// A time on the page, in the phone's 12 or 24 hour clock: a wheel on iOS,
/// typed hour and minute on Android.
class _InlineTime extends StatefulWidget {
  final String title;
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;
  final ValueChanged<bool> onValid;
  const _InlineTime({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    required this.onValid,
  });

  @override
  State<_InlineTime> createState() => _InlineTimeState();
}

class _InlineTimeState extends State<_InlineTime> {
  late final _hour = TextEditingController();
  late final _minute = TextEditingController();
  bool? _h24;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    if (h24 != _h24) {
      _h24 = h24;
      _fill(widget.value);
    }
  }

  void _fill(TimeOfDay t) {
    final h = _h24! ? t.hour : (t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod);
    _hour.text = h.toString().padLeft(2, '0');
    _minute.text = t.minute.toString().padLeft(2, '0');
  }

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  void _typed({DayPeriod? period}) {
    final h = int.tryParse(_hour.text);
    final m = int.tryParse(_minute.text);
    final h24 = _h24!;
    final ok =
        h != null && m != null && m < 60 && (h24 ? h < 24 : h >= 1 && h <= 12);
    widget.onValid(ok);
    if (!ok) return;
    final pm = (period ?? widget.value.period) == DayPeriod.pm;
    final hour = h24 ? h : (h % 12) + (pm ? 12 : 0);
    widget.onChanged(TimeOfDay(hour: hour, minute: m));
  }

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final h24 = _h24!;
    if (isCupertino(context)) {
      return Container(
        height: 132,
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: ink.glass,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Semantics(
          label: widget.title,
          child: CupertinoTheme(
            data: CupertinoThemeData(brightness: Theme.of(context).brightness),
            child: CupertinoDatePicker(
              mode: CupertinoDatePickerMode.time,
              use24hFormat: h24,
              itemExtent: 44,
              initialDateTime: DateTime(
                2000,
                1,
                1,
                widget.value.hour,
                widget.value.minute,
              ),
              onDateTimeChanged: (d) =>
                  widget.onChanged(TimeOfDay(hour: d.hour, minute: d.minute)),
            ),
          ),
        ),
      );
    }
    Widget field(TextEditingController c, String part) => SizedBox(
      width: 82,
      child: Semantics(
        label: '${widget.title} $part',
        child: TextField(
          controller: c,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          maxLength: 2,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onTap: () => c.selection = TextSelection(
            baseOffset: 0,
            extentOffset: c.text.length,
          ),
          onChanged: (_) => _typed(),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: ink.solid,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: ink.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: ink.line),
            ),
          ),
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ink.glass,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          field(_hour, 'hour'),
          const Text(':', style: TextStyle(fontSize: 22)),
          field(_minute, 'minute'),
          if (!h24)
            for (final p in DayPeriod.values)
              Pick(
                p == DayPeriod.am ? 'AM' : 'PM',
                tick: false,
                selected: widget.value.period == p,
                onTap: () => _typed(period: p),
              ),
        ],
      ),
    );
  }
}

/// A friend's initial in a blue circle.
class _Face extends StatelessWidget {
  final String name;
  const _Face(this.name);

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 30,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Color(0x3360A5FA),
    ),
    child: Text(
      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
  );
}

/// One answer on the review; tapping it edits that step.
class _ReviewRow extends StatelessWidget {
  final IconData icon;

  /// The habit's picture, in place of [icon] (the name's row).
  final String? picture;
  final String text;
  final String? small;
  final String semanticsLabel;
  final VoidCallback onTap;
  const _ReviewRow({
    required this.icon,
    this.picture,
    required this.text,
    required this.small,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              if (picture case final key?)
                HabitArt(key)
              else
                Icon(icon, size: 21, color: ink.icon),
              SizedBox(width: picture == null ? 10 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (small != null)
                      Text(
                        small!,
                        style: TextStyle(fontSize: 13, color: ink.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(Icons.edit_outlined, size: 17, color: ink.muted),
            ],
          ),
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

/// A folded list on a step: its title, what's chosen, and a chevron.
class _FoldedChoice extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData? icon;
  final VoidCallback onTap;
  const _FoldedChoice({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        button: true,
        child: Pressable(
          onTap: onTap,
          scale: 0.98,
          child: Container(
            padding: const EdgeInsets.all(12),
            constraints: const BoxConstraints(minHeight: 58),
            decoration: BoxDecoration(
              color: ink.glass,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: GlassTokens.of(context).edge,
                width: 0.5,
              ),
            ),
            child: Row(
              children: [
                if (icon case final icon?) ...[
                  Icon(icon, size: 20, color: ink.muted),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 16)),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            height: 18 / 13,
                            color: ink.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: ink.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small muted note under a step's choices.
class _Footnote extends StatelessWidget {
  final String text;
  const _Footnote(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 14, 2, 0),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 18 / 13,
        color: FlowInk.of(context).muted,
      ),
    ),
  );
}
