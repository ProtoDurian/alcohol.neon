import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

import '../../config/stakes_feature.dart';
import '../../core/error_words.dart';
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
import '../../theme/raised_paper.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_page.dart';
import '../friends/friend_relation.dart';
import '../friends/friend_watcher_sheet.dart';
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
import '../subscription/upgrade_sheet.dart';
import 'flow_widgets.dart';
import 'habit_draft.dart';
import 'habit_picture.dart';
import 'habit_picture_picker.dart';
import 'habit_editor_view.dart';
import 'time_panel.dart';

const _labels = ['Habit', 'Schedule', 'Check-in', 'Stake'];

/// The step names; the last one is [NoStakeWords.accountability] while
/// money stakes are off.
List<String> _stepLabels(bool stakes) =>
    stakes ? _labels : [..._labels.take(3), NoStakeWords.accountability];
const _review = 4;
const _done = 5;

/// The editor open in New habit's panel: one at a time.
enum _Editor { habitTime, reminder, tag, strava, charity, friends }

enum _Strava { loading, hidden, ready, error }

/// What the NFC section shows besides a found sticker.
enum _Tag { start, later, used, locked, data, error }

/// How the sticker link went at Create.
enum _Link { none, linked, failed, otherAccount }

/// New habit, Option A (Guided): 4 steps (habit, schedule, check-in, stake),
/// a review and Habit created. Schedule, Check-in and Stake sum up each
/// choice in a row; a tap opens its editor in a panel on the same page, one
/// at a time. Edit stays in [HabitEditorView]. Pops `true` once the habit
/// exists, so Today reloads.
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

  /// The red line above the button. A new one replaces the error card.
  String? _noticeText;
  String? get _notice => _noticeText;
  set _notice(String? v) {
    _noticeText = v;
    _error = null;
  }

  /// The error card above the button (create or the first tick failed),
  /// what was being done, and how to try again. A new one replaces the
  /// notice.
  Problem? _error;
  String? _errorDoing;
  VoidCallback? _errorRetry;

  void _fail(Problem p, String doing, VoidCallback retry) {
    _noticeText = null;
    _error = p;
    _errorDoing = doing;
    _errorRetry = retry;
  }

  bool _discard = false;
  bool _creating = false;
  Timer? _tick;

  bool _blocked = false;

  /// The editor in the panel, and the draft as it was when it opened, so
  /// Cancel puts it back. [_prior] says the choice was set up before.
  _Editor? _editor;
  bool _prior = false;
  ({
    String? tagId,
    bool tagWritten,
    String? tagMovesFrom,
    List<String> strava,
    String? charityId,
    String? charityName,
    int stakeCents,
  })?
  _before;

  NfcState? _nfc;
  _Tag _tag = _Tag.start;
  bool _scanning = false;
  int _scanGen = 0;
  TagScan? _pending;

  _Strava _strava = _Strava.loading;
  String? _tier;
  String? _stravaMinTier;
  bool _stravaConnected = false;
  List<String> _sportOptions = const [];

  bool _changingCharity = false;

  /// The saved default charity: the last one a habit was saved with for a
  /// money stake. Opening Charity fills it in; null when there's none yet.
  CharityPrincipalRes? _lastCharity;
  late final _charitySearch = CharitySearch(
    charities: _session.charities,
    causeRepository: _session.causes,
    savedId: _session.config?.defaultCharityId,
  );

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
    _loadLastCharity();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _checkLimit(show: false),
    );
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

  Future<Result<List<FriendRes>>> _friendsOf() async {
    final uid = _session.userId;
    if (uid == null) return const Ok(<FriendRes>[]);
    return FriendRepository(_session.auth.makeApiClient()).friends(uid);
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

  /// Checks the plan's active habit limit with live values. False when the
  /// user is at it, after the limit sheet when [show]. Unknown counts never
  /// block: zinc still enforces the limit on create.
  Future<bool> _checkLimit({bool show = true}) async {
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
    if (show) {
      setState(() => _creating = false);
      await showUpgradeSheet(
        context,
        limit: PlanLimit.habits,
        title: 'You have $max habits',
        message: 'That is the most on ${tierLabel(tier ?? 'free')}.',
        note: 'Your new habit is saved. Come back to it any time.',
      );
    }
    return false;
  }

  // ---- Navigation ----------------------------------------------------------

  /// The current step's problem, or null.
  String? _invalid() => switch (_step) {
    0 when _name.text.trim().isEmpty => 'Give your habit a name.',
    1 when _draft.days.isEmpty => 'Choose at least 1 day.',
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
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _back() {
    if (_creating) return;
    if (_discard) return setState(() => _discard = false);
    if (_editor != null) return _cancelEditor();
    if (_step == _done) {
      Navigator.of(context).pop(true);
      return;
    }
    if (_scanning) _cancelScan();
    FocusScope.of(context).unfocus();
    if (_editing) {
      // An incomplete change keeps the last valid answer.
      if (_name.text.trim().isEmpty) _name.text = _nameBefore;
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

  /// A new habit time; the reminder follows it as [followHabitTime] says.
  void _setHabitTime(TimeOfDay? time) {
    final notice = _draft.setHabitTime(time, clock: _clock);
    setState(() {
      _notice = notice;
      _editor = null;
    });
  }

  /// Done on Reminder time: a lead, a fixed time, or off (both null). A
  /// reminder asks for notification access.
  Future<void> _setReminder({int? lead, TimeOfDay? at}) async {
    setState(() {
      _editor = null;
      _notice = null;
      if (lead != null) {
        _draft.setReminderOffset(lead);
      } else {
        _draft.setCustomReminder(at);
      }
    });
    if (lead == null && at == null) return;
    if (!await CreateHabitView.askNotifications() && mounted) {
      setState(() => _blocked = true);
    }
  }

  String _reminderValue() => reminderSummary(
    habitTime: _draft.habitTime,
    reminder: _draft.reminder,
    lead: _draft.reminderOffset,
    clock: _clock,
  );

  // ---- Editors -------------------------------------------------------------

  void _open(_Editor e) {
    FocusScope.of(context).unfocus();
    setState(() {
      _editor = e;
      _notice = null;
      _before = (
        tagId: _draft.tagId,
        tagWritten: _draft.tagWritten,
        tagMovesFrom: _draft.tagMovesFrom,
        strava: _draft.strava,
        charityId: _draft.charityId,
        charityName: _draft.charityName,
        stakeCents: _draft.stakeCents,
      );
      _prior = switch (e) {
        _Editor.tag => _draft.tagId != null,
        _Editor.strava => _draft.strava.isNotEmpty,
        _Editor.charity => _draft.charityId != null,
        _Editor.friends => _draft.friends.isNotEmpty,
        _ => false,
      };
      // The last charity used is filled in; no money is staked until an
      // amount is picked, and Cancel takes it back out.
      if (e == _Editor.charity && _draft.charityId == null) {
        if (_lastCharity case final last?) {
          _draft
            ..charityId = last.id
            ..charityName = last.name;
        }
      }
      _changingCharity = false;
      if (e == _Editor.tag) {
        _tag = _Tag.start;
        _pending = null;
      }
    });
  }

  void _closeEditor() => setState(() {
    _editor = null;
    _before = null;
  });

  /// Cancel: the draft goes back to how it was when the editor opened. A
  /// sticker written meanwhile stays written, and Discard still says so.
  void _cancelEditor() {
    if (_scanning) _cancelScan();
    if (_before case final b?) {
      _draft
        ..tagId = b.tagId
        ..tagWritten = b.tagWritten || _draft.tagWritten
        ..tagMovesFrom = b.tagMovesFrom
        ..strava = b.strava
        ..charityId = b.charityId
        ..charityName = b.charityName
        ..stakeCents = b.stakeCents;
      _amount.text = b.stakeCents == 0 ? '' : _amountText(b.stakeCents);
    }
    _pending = null;
    _closeEditor();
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

  void _removeTag() {
    _draft
      ..tagId = null
      ..tagMovesFrom = null;
    _closeEditor();
  }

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

  Future<void> _loadLastCharity() async {
    final id = _session.config?.defaultCharityId;
    if (id == null || id.isEmpty) return;
    final res = await _session.charities.byId(id);
    if (!mounted) return;
    if (res case Ok(:final value)) {
      setState(() => _lastCharity = value.principal);
    }
  }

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

  Future<void> _invite() async {
    final uid = _session.userId;
    if (uid == null) return;
    final res = await FriendRepository(
      _session.auth.makeApiClient(),
    ).createInvite(uid);
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        await SharePlus.instance.share(
          ShareParams(text: 'Be my LazyTax friend: ${inviteLink(value.code)}'),
        );
      case Err(:final problem):
        showErrorToast(
          context,
          problem,
          screen: 'create_habit',
          doing: 'make an invite link',
          onRetry: _invite,
        );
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
        await showErrorSheet(
          context,
          problem,
          screen: 'create_habit',
          doing: 'set up your card',
          onRetry: _submit,
          actions: {ErrorAction.changeCard: _submit},
        );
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
      case Err(:final problem) when problem.code == 'tier_insufficient':
        setState(() => _creating = false);
        await _checkLimit();
      case Err(:final problem):
        // An unknown result may still have made the habit: look before
        // offering a retry, so there's never a second one.
        if (problem.noAnswer || problem.status >= 500) {
          final made = await _findCreated(uid, name);
          if (!mounted) return;
          if (made != null) return _finish(uid, made.$1, version: made.$2);
        }
        setState(() {
          _creating = false;
          _fail(problem, 'create your habit', _submit);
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
      await _session.rememberCharity(_draft.charityId!);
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
    if (res case Err(:final problem)) {
      // It may have landed: look before showing an error.
      final done = await _tickedToday(uid);
      if (!mounted) return;
      setState(() {
        if (done) {
          _checkedIn = true;
          _notice = null;
        } else {
          _fail(problem, 'tick ${_name.text.trim()}', () => _checkIn(tag: tag));
        }
      });
      return;
    }
    setState(() {
      _checkedIn = true;
      _notice = null;
    });
  }

  Future<bool> _tickedToday(String uid) async {
    final res = await _session.habits.overview(uid);
    if (res case Ok(:final value)) {
      for (final h in value.habits ?? const <HabitOverviewHabitRes>[]) {
        if (h.id == _habitId) return h.status.isCompleteToday;
      }
    }
    return false;
  }

  // ---- Build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    context.watch<SessionController>();
    final cupertino = isCupertino(context);
    final w = MediaQuery.sizeOf(context).width;
    final pad = w <= 360 ? 13.0 : 18.0;
    final panelOpen = _discard || _editor != null;
    final untouched = _step == 0 && !_editing && !_draft.dirty && !panelOpen;
    return PopScope(
      // iOS: swiping the sheet down asks to discard once there are answers.
      // Android: Back closes an open panel, then goes back 1 step, and asks
      // on step 1.
      canPop:
          _step == _done ||
          (!panelOpen && (cupertino ? !_draft.dirty : untouched)),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        cupertino && _step != _done && !panelOpen ? _close() : _back();
      },
      child: AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: DefaultTextStyle.merge(
            style: const TextStyle(letterSpacing: -0.2),
            // The draft stays in view under a panel, but nothing behind it
            // takes a tap, focus or a screen reader.
            child: PanelHost(
              page: _form(cupertino, pad),
              panel: _discard ? _discardPanel() : _editorPanel(),
              floating: _discard,
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(bool cupertino, double pad) => Column(
    children: [
      _header(cupertino),
      if (_step < _review && !_editing)
        StepBar(count: _labels.length, at: _step),
      Expanded(
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(pad, 12, pad, 28),
          children: [
            if (_step < _review)
              Text(
                _editing
                    ? 'Edit ${_stepLabels(StakesScope.on(context))[_step]}'
                    : '${_step + 1} of ${_labels.length} · '
                          '${_stepLabels(StakesScope.on(context))[_step]}'
                          '${_step == 2 ? ' · Optional extras' : ''}',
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
    final review = _step == _review;
    final needsCard = _draft.staked && !_session.hasPaymentConsent;
    final label = _step == _done
        ? 'Done'
        : review
        ? needsCard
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
              if (_error case final e? when _editor == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ErrorCard(
                    problem: e,
                    screen: 'create_habit',
                    doing: _errorDoing,
                    thing: 'habit',
                    name: _name.text.trim(),
                    onRetry: _errorRetry,
                    onDismiss: () => setState(() => _error = null),
                  ),
                ),
              // An open panel shows its own notice.
              if (_notice != null && _editor == null)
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
              CtaButton(label, busy: _creating, onTap: _next),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _page() {
    return switch (_step) {
      0 => _namePage(),
      1 => _schedulePage(),
      2 => _checkInPage(),
      3 => _stakePage(),
      _review => _reviewPage(),
      _ => _donePage(),
    };
  }

  /// Option A: a dim layer over the draft and a glass panel at the bottom.
  /// Keep editing comes first; Discard is the red one below it.
  /// Option A: Keep editing first, then the red Discard.
  Widget _discardPanel() {
    final ink = FlowInk.of(context);
    return Column(
      key: const ValueKey('discard'),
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
            '${_draft.tagWritten ? ' Your sticker stays set up. You can link '
                      'it to another habit later.' : ''}',
            style: TextStyle(fontSize: 15, height: 1.42, color: ink.muted),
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
              constraints: const BoxConstraints(minHeight: 48),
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
    );
  }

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
    final time = _draft.habitTime;
    return [
      const GuidedTitle('When will you do it?'),
      // Shortcuts as plain text, then the days.
      DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: ink.line)),
        ),
        // Wraps under large text instead of overflowing.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            for (final MapEntry(:key, :value) in sets.entries)
              PanelTextButton(
                key,
                onTap: () => setState(() {
                  _draft.days = {...value};
                  _notice = null;
                }),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 19),
        child: WeekdayGrid(
          days: _draft.days,
          onTap: (day) => setState(() {
            _draft.days = _draft.days.contains(day)
                ? ({..._draft.days}..remove(day))
                : {..._draft.days, day};
            _notice = null;
          }),
        ),
      ),
      SummaryRow(
        leading: Icons.schedule_rounded,
        accent: true,
        title: 'Habit time',
        value: time == null ? 'Anytime' : _clock(time),
        onTap: () => _open(_Editor.habitTime),
      ),
      const _Footnote('Check in any time before midnight.', top: 4),
      const SizedBox(height: 14),
      if (_blocked) ...[
        const GuidedLabel('Reminder time'),
        const GuidedText('Reminders are off. Allow notifications in Settings.'),
        HeroButton('Open settings', onTap: _openNotificationSettings),
        LinkButton(
          'Continue without reminders',
          onTap: () => setState(() {
            _blocked = false;
            _draft.setCustomReminder(null);
            _notice = 'No reminder will be scheduled.';
          }),
        ),
      ] else
        SummaryRow(
          leading: Icons.notifications_none_rounded,
          accent: true,
          title: 'Reminder time',
          value: _reminderValue(),
          onTap: () => _open(_Editor.reminder),
        ),
      _Footnote('${zoneCity(_zone)} time', top: 4),
    ];
  }

  List<Widget> _checkInPage() => [
    const GuidedTitle('How will you check in?'),
    const GuidedText('You can always tick by hand.'),
    if (_nfc == NfcState.on || _nfc == NfcState.off)
      SummaryRow(
        title: 'NFC tag',
        value: _draft.tagId != null
            ? _draft.tagMovesFrom != null
                  ? 'Sticker ready · Moves from “${_draft.tagMovesFrom}”'
                  : 'Sticker ready'
            : _nfc == NfcState.off
            ? 'NFC is off'
            : 'Not set up',
        onTap: () => _open(_Editor.tag),
      ),
    if (_strava != _Strava.hidden)
      SummaryRow(
        title: 'Strava',
        value: switch (_strava) {
          _Strava.loading => 'Loading…',
          _Strava.error => 'Couldn’t load. Tap to try again.',
          _ when !_stravaAllowed => 'Pro or Ultimate',
          _ when !_stravaConnected => 'Not connected',
          _ when _draft.strava.isNotEmpty =>
            _draft.strava.map(activityLabel).join(', '),
          _ => 'Connected · No activities',
        },
        onTap: _strava == _Strava.error
            ? _loadStrava
            : () => _open(_Editor.strava),
      ),
  ];

  List<Widget> _stakePage() => [
    const GuidedTitle('What happens if you miss?'),
    if (StakesScope.on(context))
      SummaryRow(
        title: 'Charity',
        value: _draft.staked
            ? '${_draft.charityName ?? 'Your charity'}, ${usd(_draft.stakeCents)}'
            : 'None',
        onTap: () => _open(_Editor.charity),
      ),
    SummaryRow(
      title: 'Friends',
      value: friendsSummary([for (final f in _draft.friends) f.username]),
      onTap: () => _open(_Editor.friends),
    ),
    if (!_draft.staked && _draft.friends.isEmpty)
      _Footnote(
        StakesScope.on(context)
            ? 'Tap Next to leave this out. No charge.'
            : 'Tap Next to leave this out.',
      ),
  ];

  /// The editor open in the panel, or null.
  Widget? _editorPanel() => switch (_editor) {
    null => null,
    _Editor.habitTime => HabitTimePanel(
      key: const ValueKey(_Editor.habitTime),
      value: _draft.habitTime,
      hasLead: _draft.reminderOffset != null,
      onDone: _setHabitTime,
      onCancel: _closeEditor,
    ),
    _Editor.reminder => ReminderPanel(
      key: const ValueKey(_Editor.reminder),
      habitTime: _draft.habitTime,
      reminder: _draft.reminder,
      lead: _draft.reminderOffset,
      onDone: _setReminder,
      onCancel: _closeEditor,
    ),
    _Editor.tag => _tagEditor(),
    _Editor.strava => _stravaEditor(),
    _Editor.charity => _charityEditor(),
    _Editor.friends => FriendPicker(
      key: const ValueKey(_Editor.friends),
      load: _friendsOf,
      initial: {for (final f in _draft.friends) f.userId},
      onDone: (picked) {
        setState(() => _draft.friends = picked);
        _closeEditor();
      },
      onCancel: _cancelEditor,
      onInvite: _invite,
    ),
  };

  /// A glass block with what is set up: "Sticker ready", "Not set up".
  Widget _stateCard(String title, String small) {
    final ink = FlowInk.of(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: ink.glass,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(small, style: TextStyle(fontSize: 14, color: ink.muted)),
        ],
      ),
    );
  }

  Widget _tagEditor() {
    final ink = FlowInk.of(context);
    const warning = _Footnote(
      'Blank stickers are set up permanently. This can’t be undone.',
    );
    final another = HeroButton('Use another sticker', onTap: _scan);
    final List<Widget> body;
    if (_scanning) {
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
        _stateCard(
          _draft.tagWritten ? 'Sticker set up' : 'Sticker ready',
          _draft.tagMovesFrom != null
              ? 'It moves from “${_draft.tagMovesFrom}” when you create this '
                    'habit.'
              : 'Scan this sticker to check in.',
        ),
        HeroButton('Scan a different tag', soft: true, onTap: _scan),
        if (_prior)
          const _Footnote('Removing the tag leaves the sticker set up.'),
      ];
    } else if (_nfc == NfcState.off) {
      body = [
        const GuidedText('NFC is off. Turn it on in Settings to scan.'),
        HeroButton(
          'Open NFC settings',
          onTap: CreateHabitView.tags.openSettings,
        ),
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
        _Tag.start || _Tag.later => [
          _stateCard('Not set up', 'Scan this sticker to check in.'),
          HeroButton('Scan tag', icon: Icons.nfc_rounded, onTap: _scan),
          warning,
        ],
      };
    }
    return PanelFrame(
      key: const ValueKey(_Editor.tag),
      title: 'NFC tag',
      onCancel: _cancelEditor,
      onDone: _draft.tagId != null && !_scanning ? _closeEditor : null,
      removeLabel: _prior && !_scanning ? 'Remove tag' : null,
      onRemove: _removeTag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: body,
      ),
    );
  }

  Widget _stravaEditor() {
    final ink = FlowInk.of(context);
    final picks = _draft.strava.length;
    final List<Widget> body;
    switch (_strava) {
      case _Strava.loading:
        body = [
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
      case _Strava.error || _Strava.hidden:
        body = [HeroButton('Try again', onTap: _loadStrava)];
      case _Strava.ready when !_stravaAllowed:
        body = [
          const GuidedText('Strava needs Pro or Ultimate.'),
          HeroButton('See Pro and Ultimate', onTap: _openPlans),
        ];
      case _Strava.ready when !_stravaConnected:
        body = [
          const GuidedText('Connect to choose activities that count.'),
          HeroButton(
            'Connect Strava',
            icon: Icons.directions_run_rounded,
            onTap: _connectStrava,
          ),
        ];
      case _Strava.ready:
        body = [
          _Footnote(
            'Connected. Recorded activities count at any length. Manual '
            'Strava entries don’t.'
            '${_prior ? ' Removing Strava keeps your account connected.' : ''}',
            top: 0,
          ),
          const SizedBox(height: 10),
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
          ),
        ];
    }
    return PanelFrame(
      key: const ValueKey(_Editor.strava),
      title: 'Strava',
      onCancel: _cancelEditor,
      doneLabel: picks == 0 ? 'Done' : 'Done · $picks selected',
      onDone: picks == 0 ? null : _closeEditor,
      removeLabel: _prior ? 'Remove Strava' : null,
      onRemove: () {
        _draft.strava = const [];
        _closeEditor();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: body,
      ),
    );
  }

  Widget _charityEditor() {
    final ink = FlowInk.of(context);
    final finding = _draft.charityId == null || _changingCharity;
    void remove() {
      _removeMoney();
      _closeEditor();
    }

    if (finding) {
      return PanelFrame(
        key: const ValueKey('charity-find'),
        title: 'Find a charity',
        onCancel: _changingCharity
            ? () => setState(() => _changingCharity = false)
            : _cancelEditor,
        doneLabel: '',
        removeLabel: _prior ? 'Remove charity' : null,
        onRemove: remove,
        child: CharityFinder(search: _charitySearch, onPick: _pickCharity),
      );
    }
    return PanelFrame(
      key: const ValueKey(_Editor.charity),
      title: 'Charity',
      onCancel: _cancelEditor,
      onDone: _draft.staked ? _closeEditor : null,
      removeLabel: _prior ? 'Remove charity' : null,
      onRemove: remove,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PaperCard(
            radius: const BorderRadius.all(Radius.circular(16)),
            padding: const EdgeInsets.fromLTRB(13, 13, 13, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _draft.charityName ?? 'Your charity',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_lastCharity != null &&
                    _draft.charityId == _lastCharity?.id)
                  Text(
                    'Last one you used',
                    style: TextStyle(fontSize: 14, color: ink.muted),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PanelTextButton(
                    'Change charity',
                    onTap: () => setState(() => _changingCharity = true),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Donation per miss in US dollars',
            style: TextStyle(fontSize: 14, color: ink.muted),
          ),
          const SizedBox(height: 8),
          PickRow([
            for (final d in const [1, 5, 10, 20])
              Pick(
                '\$$d',
                expand: true,
                selected: _draft.stakeCents == d * 100,
                onTap: () => _setAmount(d),
              ),
          ]),
          const SizedBox(height: 8),
          GuidedField(
            controller: _amount,
            label: 'Amount in US dollars',
            hint: 'Other amount',
            size: 18,
            keyboard: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _typedAmount,
          ),
          _Footnote(
            _notice ?? 'US\$0.01 to US\$10,000. Up to 2 decimal places.',
            top: 6,
            color: _notice == null ? null : ink.red,
          ),
        ],
      ),
    );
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
    final proof = [
      if (_draft.nfc) 'NFC tag',
      if (_draft.strava.isNotEmpty)
        'Strava: ${_draft.strava.map(activityLabel).join(', ')}',
    ].join(' + ');
    final rows = <String>[
      _name.text.trim(),
      '${_draft.daysLabel} · ${time == null ? 'Anytime' : _clock(time)} · '
          'Reminder: ${_reminderValue()}',
      proof.isEmpty ? 'Tick by hand' : proof,
      [
        if (StakesScope.on(context))
          _draft.staked
              ? '${usd(_draft.stakeCents)} to ${_draft.charityName ?? 'your charity'} per miss'
              : 'No charge',
        _draft.friends.isEmpty
            ? 'Friends: None'
            : friendsSummary([for (final f in _draft.friends) f.username]),
      ].join('\n'),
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
            for (final (i, value) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: ink.line),
              _ReviewRow(
                picture: i == 0 ? _picture.shown : null,
                label: _stepLabels(StakesScope.on(context))[i],
                value: value,
                onTap: () => _edit(i),
              ),
            ],
          ],
        ),
      ),
      // Free has no freezes.
      GuidedText(
        _tier?.toLowerCase() == 'free'
            ? 'A skip covers a missed day.'
            : 'A skip or freeze covers a missed day.',
      ),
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

/// One step on the review: its name, the answer and Edit. Tapping it opens
/// that step.
class _ReviewRow extends StatelessWidget {
  /// The habit's picture, on the Habit row.
  final String? picture;
  final String label;
  final String value;
  final VoidCallback onTap;
  const _ReviewRow({
    this.picture,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Semantics(
      button: true,
      label: 'Edit $label: $value',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
          child: Row(
            children: [
              if (picture case final key?) ...[
                HabitArt(key, size: 32, radius: 8),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(fontSize: 13, color: ink.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Edit',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: ink.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Manage habits from the limit: each active habit opens its editor, where
/// it can be paused.
class _Footnote extends StatelessWidget {
  final String text;
  final double top;
  final Color? color;
  const _Footnote(this.text, {this.top = 14, this.color});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(2, top, 2, 0),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 18 / 13,
        color: color ?? FlowInk.of(context).muted,
      ),
    ),
  );
}
