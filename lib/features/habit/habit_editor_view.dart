import 'package:flutter/material.dart';

import '../../widgets/app_loader.dart';

import 'package:provider/provider.dart';

import '../../config/stakes_feature.dart';
import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/friend_stake_repository.dart';
import '../../data/proof_repository.dart';
import '../../generated/zinc/models/charity_principal_res.dart';
import '../../generated/zinc/models/create_habit_req.dart';
import '../../generated/zinc/models/habit_version_res.dart';
import '../../generated/zinc/models/update_habit_req.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_page.dart';
import '../charity/charity_picker.dart';
import '../friends/friend_watcher_sheet.dart';
import '../nfc/link_tag_flow.dart';
import '../payment/consent_service.dart';
import '../strava/strava_proof_tile.dart';
import '../strava/strava_settings.dart';
import 'flow_widgets.dart';
import 'habit_draft.dart';
import 'habit_picture.dart';
import 'habit_picture_picker.dart';
import 'stake_sheet.dart';
import 'time_panel.dart';

/// M3 — create / edit a habit. Field contract mirrors argon (verified against
/// zinc's HabitValidator): day names are PascalCase (e.g. "Monday"),
/// habitTime is "HH:mm" and notificationTime "HH:mm:ss", both optional (null
/// when unset; every day ends at local midnight, so there's no deadline), stake is a non-negative decimal string ("0"
/// when none), timezone comes from the user's configuration. A charity is only
/// asked for (and sent) when the stake is above 0. On save it pops `true` so
/// the dashboard refreshes.
class HabitEditorView extends StatefulWidget {
  /// Null → create. Non-null → edit (prefilled from `GET /Habit/{userId}/{id}`).
  final String? habitId;

  /// Edit only: the habit's current enabled state (UpdateHabitReq requires it;
  /// HabitVersionRes doesn't carry it, so the dashboard supplies it).
  final bool initialEnabled;

  const HabitEditorView({super.key, this.habitId, this.initialEnabled = true});

  bool get isEdit => habitId != null;

  @override
  State<HabitEditorView> createState() => _HabitEditorViewState();
}

/// (key sent to zinc, short label). Day names must be PascalCase — zinc's
/// UpdateHabitReq validator parses them case-sensitively.
const _weekDays = <(String, String)>[
  ('Monday', 'Mon'),
  ('Tuesday', 'Tue'),
  ('Wednesday', 'Wed'),
  ('Thursday', 'Thu'),
  ('Friday', 'Fri'),
  ('Saturday', 'Sat'),
  ('Sunday', 'Sun'),
];

class _HabitEditorViewState extends State<HabitEditorView> {
  final _task = TextEditingController();
  final _stake = TextEditingController(text: '0');
  final _days = <String>{
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  };
  // When the user plans to do it, and when to remind them. Both optional;
  // new habits start with neither.
  TimeOfDay? _habitTime;
  TimeOfDay? _reminder;
  // Minutes before the habit time when the reminder follows it; null when
  // it is off or a fixed time. [_timeNotice] says why a lead turned off.
  int? _lead;
  String? _timeNotice;
  String? _charityId;
  String? _charityName;
  String? _existingTimezone;

  // New habit only: proof chosen before Create, set up once the habit exists.
  List<String> _stravaDraft = const [];
  bool _nfcDraft = false;

  // The "Tell my friends" stake. zinc keys it by habit id, so New habit saves
  // it after Create and Edit saves each change straight away.
  List<FriendRes> _friendsDraft = const [];
  bool _friendsAvailable = true; // false when zinc has no FriendStake route
  Problem? _friendsError; // Edit: loading the friends failed
  bool _friendsSaving = false;

  // The picture: picked by hand or saved (null follows the name). An older
  // habit with no saved key starts on its name's match, [_pictureSuggested],
  // saved only by Save changes. A saved key this app doesn't know shows
  // Default and is kept unless another picture is picked.
  String? _picture;
  bool _pictureSuggested = false;
  bool _pictureUnknown = false;

  HabitPictureChoice get _pictureChoice => HabitPictureChoice(
    name: _task.text,
    picked: _picture,
    suggested: _pictureSuggested,
    unknown: _pictureUnknown,
  );

  /// What Save sends: null keeps an unknown saved key; otherwise the
  /// picture on screen.
  String? get _pictureWire => _pictureUnknown ? null : _pictureChoice.shown;

  void _setPicture(String? key) => setState(() {
    _picture = key;
    _pictureSuggested = false;
    _pictureUnknown = false;
  });

  bool _enabled = true;
  bool _loading = false; // loading an existing habit (edit)
  bool _saving = false;

  /// One error at a time over the form: a short line of our own (a field
  /// is missing) or the error card of a failed load, save or delete, with
  /// what was being done and how to try again.
  String? _invalid;
  Problem? _error;
  String? _errorDoing;
  VoidCallback? _errorRetry;

  void _fail(Problem p, String doing, VoidCallback? retry) {
    _invalid = null;
    _error = p;
    _errorDoing = doing;
    _errorRetry = retry;
  }

  void _invalidate(String line) {
    _error = null;
    _invalid = line;
  }

  @override
  void initState() {
    super.initState();
    _enabled = widget.initialEnabled;
    if (widget.isEdit) {
      _loadExisting();
      _loadFriends();
    } else {
      _prefillDefaultCharity();
    }
  }

  @override
  void dispose() {
    _task.dispose();
    _stake.dispose();
    super.dispose();
  }

  SessionController get _session => context.read<SessionController>();

  Future<void> _loadExisting() async {
    final uid = _session.userId;
    if (uid == null) return;
    setState(() => _loading = true);
    final res = await _session.habits.byId(uid, widget.habitId!);
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        // HabitVersionRes is flat (no `principal` wrapper, unlike Charity/User).
        final h = value;
        _task.text = h.task ?? '';
        _stake.text = h.stake ?? '0';
        final key = h.pictureKey;
        if (key == null || key.isEmpty) {
          _picture = suggestPicture(_task.text);
          _pictureSuggested = true;
        } else {
          _picture = key;
          _pictureUnknown = pictureByKey(key) == null;
        }
        _habitTime = _parseTime(h.habitTime);
        _reminder = _parseTime(h.notificationTime);
        _lead = leadFromClocks(_habitTime, _reminder);
        _existingTimezone = h.timezone;
        _days
          ..clear()
          ..addAll(h.daysOfWeek ?? const []);
        // A habit with no charity (no stake) gets the default charity, like
        // a new one, in case a stake is added.
        if (h.charityId?.isNotEmpty ?? false) {
          _charityId = h.charityId;
          _loadCharityName(h.charityId);
        } else {
          _prefillDefaultCharity();
        }
      case Err(:final problem):
        _fail(problem, 'open this habit', _loadExisting);
    }
    setState(() => _loading = false);
  }

  Future<void> _loadFriends() async {
    final uid = _session.userId;
    if (uid == null) return;
    final res = await FriendStakeRepository(
      _session.auth.makeApiClient(),
    ).get(uid, widget.habitId!);
    if (!mounted) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          _friendsDraft = [
            for (final w in value.friends)
              FriendRes(userId: w.userId, username: w.username),
          ];
        case Err(:final problem) when problem.status == 404:
          _friendsAvailable = false;
        case Err(:final problem):
          _friendsError = problem;
      }
    });
  }

  Future<void> _prefillDefaultCharity() async {
    final id = _session.config?.defaultCharityId;
    if (id == null || id.isEmpty) return;
    _charityId = id;
    _loadCharityName(id);
  }

  Future<void> _loadCharityName(String? id) async {
    if (id == null || id.isEmpty) return;
    final res = await _session.charities.byId(id);
    if (!mounted) return;
    if (res case Ok(:final value)) {
      setState(() => _charityName = value.principal.name);
    }
  }

  static TimeOfDay? _parseTime(String? hhmmss) {
    if (hhmmss == null) return null;
    final parts = hhmmss.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  static String? _wire(TimeOfDay? t, {bool seconds = false}) {
    if (t == null) return null;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}${seconds ? ':00' : ''}';
  }

  String _stakeDisplay() {
    final v = double.tryParse(_stake.text.trim()) ?? 0;
    return v <= 0 ? 'No stake' : 'USD ${v.toStringAsFixed(2)}';
  }

  String get _stakeWire {
    final t = _stake.text.trim();
    return t.isEmpty ? '0' : t;
  }

  bool get _staked => (double.tryParse(_stakeWire) ?? 0) > 0;

  bool get _hasCharity => _charityId?.isNotEmpty ?? false;

  /// A time panel in a glass sheet; its Done and Cancel close the sheet.
  Future<void> _showTimePanel(Widget Function(VoidCallback close) panel) =>
      showGlassSheet<void>(
        context,
        (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: panel(() => Navigator.pop(ctx)),
          ),
        ),
      );

  /// Habit time: a lead reminder follows it, or turns off with a notice.
  Future<void> _editHabitTime() => _showTimePanel(
    (close) => HabitTimePanel(
      value: _habitTime,
      hasLead: _lead != null,
      onCancel: close,
      onDone: (time) {
        close();
        final moved = followHabitTime(
          time,
          reminder: _reminder,
          lead: _lead,
          clock: (t) => t.format(context),
        );
        setState(() {
          _habitTime = time;
          _reminder = moved.reminder;
          _lead = moved.lead;
          _timeNotice = moved.notice;
        });
      },
    ),
  );

  /// Reminder time: off, a lead before the habit time, or a fixed time.
  Future<void> _editReminder() => _showTimePanel(
    (close) => ReminderPanel(
      habitTime: _habitTime,
      reminder: _reminder,
      lead: _lead,
      onCancel: close,
      onDone: ({int? lead, TimeOfDay? at}) {
        close();
        setState(() {
          _lead = lead;
          _reminder = lead == null
              ? at
              : fromMinutes(minutesOf(_habitTime!) - lead);
          _timeNotice = null;
        });
      },
    ),
  );

  Future<void> _pickCharity() async {
    final picked = await Navigator.of(context).push<CharityPrincipalRes>(
      MaterialPageRoute(
        builder: (_) => CharityPicker(
          repository: _session.charities,
          causeRepository: _session.causes,
          selectedId: _charityId,
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _charityId = picked.id;
        _charityName = picked.name;
      });
    }
  }

  /// A 400's field errors as the short line of the field they name, so
  /// that field is marked in our own words. Null when none is one we know.
  String? _fieldLine(Problem p) {
    for (final key in (p.errors ?? const {}).keys) {
      switch (key.toLowerCase()) {
        case 'task':
          return 'Give the habit a name';
        case 'daysofweek':
          return 'Choose at least one day';
        case 'charityid':
          return 'Choose a charity';
        case 'stake':
          return 'Stake must be a number';
      }
    }
    return null;
  }

  String? _validate() {
    if (_task.text.trim().isEmpty) return 'Give the habit a name';
    if (_days.isEmpty) return 'Choose at least one day';
    if (_staked && !_hasCharity) return 'Choose a charity';
    if (double.tryParse(_stakeWire) == null) return 'Stake must be a number';
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _invalidate(problem));
      return;
    }
    final uid = _session.userId;
    if (uid == null) return;
    // Account settings are defaults for new habits, not a timezone migration.
    final tz = widget.isEdit
        ? _existingTimezone
        : _session.config?.timezone ?? 'UTC';
    if (tz == null || tz.isEmpty) {
      setState(() => _invalidate('Reload the habit before saving.'));
      return;
    }
    // zinc validates DaysOfWeek case-sensitively on update — keep canonical order.
    final days = [
      for (final (key, _) in _weekDays)
        if (_days.contains(key)) key,
    ];

    setState(() {
      _saving = true;
      _error = null;
      _invalid = null;
    });

    // Gate staked habits on payment consent. A positive stake needs a card on
    // file, so collect consent first; only proceed if it succeeds. Truth is the
    // session's cached `/consent` GET, never the Logto claim.
    // While money stakes are off, an old stake is sent back unchanged and
    // needs no card.
    if (StakesFeature.on && _staked && !_session.hasPaymentConsent) {
      final consent = await ConsentService(_session).ensureConsent(context);
      if (!mounted) return;
      if (consent case Err(:final problem)) {
        setState(() {
          _saving = false;
          // Cancelled: nothing went wrong.
          if (!identical(problem, ConsentService.cancelled)) {
            _fail(problem, 'set up your card', _save);
          }
        });
        return;
      }
    }

    // With nothing at stake there is no charity to pay, so none is saved.
    final charityId = _staked ? _charityId : null;
    Result<dynamic> res;
    if (widget.isEdit) {
      final req = UpdateHabitReq(
        task: _task.text.trim(),
        daysOfWeek: days,
        habitTime: _wire(_habitTime),
        notificationTime: _wire(_reminder, seconds: true),
        stake: _stakeWire,
        charityId: charityId,
        enabled: _enabled,
        timezone: tz,
        pictureKey: _pictureWire,
      );
      res = await _session.habits.update(uid, widget.habitId!, req);
      // No clear answer: it may have saved. Reload first, and if the habit
      // now holds what was sent, that is the result.
      if (res case Err(
        :final problem,
      ) when problem.noAnswer || problem.status >= 500) {
        final again = await _session.habits.byId(uid, widget.habitId!);
        if (again case Ok(:final value) when _holds(value, req)) {
          res = Ok(value);
        }
        if (!mounted) return;
      }
    } else {
      res = await _session.habits.create(
        uid,
        CreateHabitReq(
          task: _task.text.trim(),
          daysOfWeek: days,
          habitTime: _wire(_habitTime),
          notificationTime: _wire(_reminder, seconds: true),
          stake: _stakeWire,
          charityId: charityId,
          timezone: tz,
          pictureKey: _pictureWire,
        ),
      );
    }

    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        if (charityId != null) await _session.rememberCharity(charityId);
        if (!mounted) return;
        if (!widget.isEdit && value is HabitVersionRes) {
          return _setUpAfterCreate(uid, value.habitId);
        }
        Navigator.of(context).pop(true);
      case Err(:final problem):
        final field = _fieldLine(problem);
        // A new habit with no answer may have been made: no Try again, so
        // there's never a second one. A save of the same answers is safe.
        final unknown = problem.noAnswer || problem.status >= 500;
        setState(() {
          _saving = false;
          if (field != null) {
            _invalidate(field);
          } else {
            _fail(
              problem,
              widget.isEdit ? 'save ${_task.text.trim()}' : 'create the habit',
              widget.isEdit || !unknown ? _save : null,
            );
          }
        });
    }
  }

  /// Whether the saved habit [h] holds what [req] sent. A null picture key
  /// keeps the saved one, so it matches any.
  static bool _holds(HabitVersionRes h, UpdateHabitReq req) {
    String? clock(String? t) =>
        t == null || t.length < 5 ? t : t.substring(0, 5);
    final days = h.daysOfWeek ?? const [];
    final sent = req.daysOfWeek ?? const [];
    return h.task == req.task &&
        days.length == sent.length &&
        days.toSet().containsAll(sent) &&
        clock(h.habitTime) == clock(req.habitTime) &&
        clock(h.notificationTime) == clock(req.notificationTime) &&
        double.tryParse(h.stake ?? '0') == double.tryParse(req.stake ?? '0') &&
        (h.charityId ?? '') == (req.charityId ?? '') &&
        h.timezone == req.timezone &&
        (req.pictureKey == null || h.pictureKey == req.pictureKey);
  }

  /// After Create: tells the chosen friends, binds the Strava proof and links
  /// an NFC tag if they were switched on. The habit already exists, so a
  /// failure doesn't undo it: the editor reopens on the new habit, saying
  /// what wasn't set up, where each can be tried again.
  Future<void> _setUpAfterCreate(String uid, String habitId) async {
    final name = _task.text.trim();
    final failed = <String>[];
    if (_friendsDraft.isNotEmpty) {
      final saved = await _saveFriends(
        uid,
        habitId,
        _friendsDraft,
        doing: 'save your friends',
      );
      if (!saved) failed.add('your friends');
      if (!mounted) return;
    }
    if (_stravaDraft.isNotEmpty) {
      final bound = await ProofRepository(_session.auth.makeApiClient()).bind(
        uid,
        habitId,
        pluginKey: stravaPluginKey,
        settings: encodeStravaSettings(_stravaDraft),
      );
      if (!mounted) return;
      if (bound case Err()) failed.add('Strava');
    }
    if (_nfcDraft) {
      final scan = await _askToScan(name);
      if (!mounted) return;
      if (scan &&
          !await runLinkTagFlow(context, habitId: habitId, habitName: name)) {
        failed.add('the NFC tag');
      }
      if (!mounted) return;
    }
    final navigator = Navigator.of(context);
    if (failed.isEmpty) {
      navigator.pop(true);
      return;
    }
    final plural = failed.length > 1 || failed.single == 'your friends';
    showGlassToast(
      context,
      '“$name” is created, but ${failed.join(' and ')} '
      '${plural ? 'aren’t' : 'isn’t'} set up. Try again here.',
      duration: const Duration(seconds: 8),
    );
    navigator.pushReplacement(
      MaterialPageRoute<bool>(
        builder: (_) => HabitEditorView(habitId: habitId),
      ),
      result: true,
    );
  }

  /// Saves [friends] as the habit's friends stake. On failure a sheet says
  /// it couldn't [doing] and offers to try again; false when the user closes
  /// it.
  Future<bool> _saveFriends(
    String uid,
    String habitId,
    List<FriendRes> friends, {
    required String doing,
  }) async {
    final stakes = FriendStakeRepository(_session.auth.makeApiClient());
    final ids = [for (final f in friends) f.userId];
    while (true) {
      final res = await stakes.set(uid, habitId, ids);
      if (!mounted) return false;
      final Problem problem;
      switch (res) {
        case Ok():
          return true;
        case Err(problem: final p):
          problem = p;
      }
      var retry = false;
      await showErrorSheet(
        context,
        problem,
        screen: 'habit_editor',
        doing: doing,
        thing: 'habit',
        onRetry: () => retry = true,
      );
      if (!retry || !mounted) return false;
    }
  }

  Future<void> _pickFriends() async {
    final uid = _session.userId;
    if (uid == null) return;
    final friends = FriendRepository(_session.auth.makeApiClient());
    final picked = await pickFriendWatchers(
      context,
      load: () => friends.friends(uid),
      initial: {for (final f in _friendsDraft) f.userId},
    );
    if (picked != null && mounted) await _setFriends(picked);
  }

  /// New habit keeps [friends] for after Create; Edit saves them now.
  Future<void> _setFriends(List<FriendRes> friends) async {
    final uid = _session.userId;
    if (!widget.isEdit || uid == null) {
      setState(() => _friendsDraft = friends);
      return;
    }
    setState(() => _friendsSaving = true);
    final saved = await _saveFriends(
      uid,
      widget.habitId!,
      friends,
      doing: 'save your friends',
    );
    if (!mounted) return;
    setState(() {
      _friendsSaving = false;
      if (saved) _friendsDraft = friends;
    });
  }

  /// Stake types not on the habit yet, offered by "Add a stake".
  List<_StakeKind> get _addableStakes => [
    if (!_staked && StakesFeature.on) _StakeKind.money,
    if (_friendsAvailable && _friendsError == null && _friendsDraft.isEmpty)
      _StakeKind.friends,
  ];

  /// "Add a stake": pick a type first; only then its own input opens.
  Future<void> _addStake() async {
    // Friends are the only kind while money stakes are off.
    if (!StakesFeature.on) return _pickFriends();
    final kind = await showGlassSheet<_StakeKind>(
      context,
      (_) => _StakeTypeSheet(kinds: _addableStakes),
    );
    if (kind == null || !mounted) return;
    switch (kind) {
      case _StakeKind.money:
        await _editMoney();
      case _StakeKind.friends:
        await _pickFriends();
    }
  }

  Future<void> _editMoney() async {
    final picked = await showStakeSheet(
      context,
      initial: _staked ? _stake.text : null,
    );
    if (picked != null && mounted) setState(() => _stake.text = picked);
  }

  String get _friendsDraftLabel => switch (_friendsDraft) {
    [] => 'Off',
    [final one] => one.username,
    final all => '${all.length} friends',
  };

  /// Asks to scan the NFC tag now; false when the user picks "Not now".
  Future<bool> _askToScan(String name) async {
    final scan = await showGlassSheet<bool>(context, (ctx) {
      final t = GlassTokens.of(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.nfc_rounded, size: 48, color: t.accent),
              const SizedBox(height: 12),
              Text(
                'Link an NFC tag to “$name”',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Tap the sticker any day to complete the habit.',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.muted),
              ),
              const SizedBox(height: 20),
              GlassButton(
                label: 'Scan tag',
                onPressed: () => Navigator.pop(ctx, true),
              ),
              GlassTextButton(
                label: 'Not now',
                muted: true,
                onPressed: () => Navigator.pop(ctx, false),
              ),
            ],
          ),
        ),
      );
    });
    return scan ?? false;
  }

  Future<void> _delete() async {
    final uid = _session.userId;
    if (uid == null) return;
    final name = _task.text.trim();
    final confirmed = await showGlassConfirm(
      context,
      title: 'Delete habit?',
      message:
          'This removes ${name.isEmpty ? 'the habit' : name} and its history. '
          'It can’t be undone.',
      confirmLabel: 'Delete habit',
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    final res = await _session.habits.remove(uid, widget.habitId!);
    if (!mounted) return;
    switch (res) {
      case Ok():
        Navigator.of(context).pop(true);
      case Err(:final problem):
        setState(() {
          _saving = false;
          _fail(
            problem,
            'delete ${name.isEmpty ? 'the habit' : name}',
            _delete,
          );
        });
    }
  }

  /// "Weekdays · at 07:00 · nothing at stake", under the name.
  String _summary(BuildContext context) {
    const weekdays = {'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'};
    final String days;
    if (_days.length == 7) {
      days = 'Every day';
    } else if (_days.length == 5 && _days.containsAll(weekdays)) {
      days = 'Weekdays';
    } else if (_days.length == 2 && _days.containsAll({'Saturday', 'Sunday'})) {
      days = 'Weekends';
    } else if (_days.isEmpty) {
      days = 'No days yet';
    } else {
      days = [
        for (final (key, label) in _weekDays)
          if (_days.contains(key)) label,
      ].join(', ');
    }
    final stakes = StakesScope.on(context);
    final money = _staked && stakes
        ? '${_stakeDisplay()} to ${_charityName ?? 'a charity you choose'}'
        : null;
    final friends = _friendsDraft.isEmpty ? null : 'friends told';
    final stake = switch ((money, friends)) {
      (null, null) => stakes ? 'nothing at stake' : 'no one told',
      (final m?, null) => '$m if you miss',
      (null, final f?) => '$f if you miss',
      (final m?, final f?) => '$m and $f if you miss',
    };
    final time = _habitTime ?? _reminder;
    return [
      days,
      if (time != null) 'at ${time.format(context)}',
      stake,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final session = context.watch<SessionController>();
    final hasDefaultCharity =
        session.config?.defaultCharityId?.isNotEmpty ?? false;
    final stakes = StakesScope.on(context);
    final stakeFooter = [
      if (stakes && !_staked && _friendsDraft.isEmpty)
        'Nothing happens yet when you miss a day. Add money, friends or both.',
      if (!stakes && _friendsDraft.isEmpty)
        'Nothing happens yet when you miss a day. Add friends to tell.',
      if (stakes && _staked && !hasDefaultCharity)
        'A charity is only needed because there’s money at stake. The '
            'last one you use is filled in next time.',
      if (widget.isEdit && _friendsAvailable)
        'Friends save as soon as you change them.',
    ].join(' ');
    final title = widget.isEdit ? 'Edit habit' : 'New habit';
    if (_loading) {
      return GlassPage(
        title: title,
        modal: !widget.isEdit,
        children: const [SizedBox(height: 240, child: AppLoader())],
      );
    }
    final name = _task.text.trim().isEmpty ? 'this habit' : _task.text.trim();
    return GlassPage(
      title: title,
      modal: !widget.isEdit,
      dock: GlassButton(
        label: widget.isEdit ? 'Save changes' : 'Create habit',
        busy: _saving,
        onPressed: _save,
      ),
      children: [
        if (_invalid != null)
          GlassBanner(
            icon: Icons.error_outline_rounded,
            title: _invalid!,
            error: true,
          ),
        if (_error case final e?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ErrorCard(
              problem: e,
              screen: 'habit_editor',
              doing: _errorDoing,
              thing: 'habit',
              name: _task.text.trim(),
              onRetry: _errorRetry,
              onDismiss: () => setState(() => _error = null),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Glass(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HabitPicturePicker(
                  choice: _pictureChoice,
                  onPick: _setPicture,
                  onUseSuggestion: () => _setPicture(null),
                  summary: _summary(context),
                  field: MergeSemantics(
                    child: Semantics(
                      label: 'Habit name',
                      child: TextField(
                        controller: _task,
                        maxLength: 256,
                        autofocus: !widget.isEdit,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.45,
                            ),
                        decoration: InputDecoration(
                          hintText: 'Name your habit',
                          hintStyle: TextStyle(color: t.muted),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          counterText: '',
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const GlassHeading('Days'),
        Glass(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: WeekdayGrid(
            days: _days,
            onTap: (key) => setState(
              () => _days.contains(key) ? _days.remove(key) : _days.add(key),
            ),
          ),
        ),
        GlassSection(
          title: 'Time',
          footer:
              _timeNotice ??
              'Habit time places it in Morning, Afternoon or Evening on '
                  'Today. The day still ends at midnight.',
          children: [
            GlassRow(
              leading: const Icon(Icons.schedule_rounded),
              title: 'Habit time',
              subtitle: _habitTime?.format(context) ?? 'Anytime',
              onTap: _editHabitTime,
            ),
            GlassRow(
              leading: const Icon(Icons.notifications_none_rounded),
              title: 'Reminder time',
              // Under the title, so "15 min before · 6:45 AM" fits.
              subtitle: reminderSummary(
                habitTime: _habitTime,
                reminder: _reminder,
                lead: _lead,
                clock: (t) => t.format(context),
              ),
              onTap: _editReminder,
            ),
          ],
        ),
        GlassSection(
          title: 'If you miss',
          footer: stakeFooter.isEmpty ? null : stakeFooter,
          children: [
            if (_staked && stakes) ...[
              GlassRow(
                leading: Icon(Icons.attach_money_rounded, color: t.accent),
                title: 'Money',
                value: _stakeDisplay(),
                onTap: _editMoney,
                trailing: _RemoveButton(
                  label: 'Remove money stake',
                  onTap: () => setState(() => _stake.text = '0'),
                ),
              ),
              // Only the charity's name, on one line, so long names fit.
              GlassRow(
                leading: const Icon(Icons.volunteer_activism),
                title: _charityName ?? 'Choose a charity',
                accent: _charityName == null,
                onTap: _pickCharity,
              ),
            ],
            if (_friendsError case final e?)
              ErrorCard(
                problem: e,
                screen: 'habit_editor',
                doing: 'load your friends',
                onRetry: () {
                  setState(() => _friendsError = null);
                  _loadFriends();
                },
              )
            else if (_friendsDraft.isNotEmpty)
              GlassRow(
                leading: Icon(Icons.campaign_outlined, color: t.accent),
                title: 'Tell my friends',
                value: _friendsDraftLabel,
                onTap: _friendsSaving ? null : _pickFriends,
                trailing: _friendsSaving
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.muted,
                        ),
                      )
                    : _RemoveButton(
                        label: 'Remove friends',
                        onTap: () => _setFriends(const []),
                      ),
              ),
            if (_addableStakes.isNotEmpty)
              GlassRow(
                leading: Icon(Icons.add_rounded, color: t.accent),
                title: stakes ? 'Add a stake' : 'Add friends',
                accent: true,
                onTap: _addStake,
              ),
          ],
        ),
        const GlassHeading('Proof'),
        if (widget.isEdit) ...[
          StravaProofTile(habitId: widget.habitId!),
          const SizedBox(height: 8),
          Glass(
            child: GlassRow(
              leading: const Icon(Icons.nfc_rounded),
              title: 'Link NFC tag',
              subtitle: 'Tap a sticker to complete this habit',
              onTap: () => runLinkTagFlow(
                context,
                habitId: widget.habitId!,
                habitName: name,
              ),
            ),
          ),
          const GlassFooter('Proof saves as soon as you change it.'),
          GlassSection(
            title: 'Status',
            children: [
              GlassRow(
                leading: const Icon(Icons.pause_rounded),
                title: 'Pause this habit',
                subtitle: stakes
                    ? 'No checks or charges while paused'
                    : 'No checks while paused',
                trailing: GlassSwitch(
                  value: !_enabled,
                  onChanged: (v) => setState(() => _enabled = !v),
                ),
              ),
            ],
          ),
          GlassSection(
            children: [
              GlassRow(
                title: 'Delete habit',
                destructive: true,
                centered: true,
                chevron: false,
                onTap: _saving ? null : _delete,
              ),
            ],
          ),
        ] else ...[
          StravaProofTile.draft(
            draft: _stravaDraft,
            onDraftChanged: (v) => setState(() => _stravaDraft = v),
          ),
          const SizedBox(height: 8),
          Glass(
            child: GlassRow(
              leading: const Icon(Icons.nfc_rounded),
              title: 'NFC tag',
              subtitle: _nfcDraft ? 'Scan it after Create' : 'Tap a sticker',
              trailing: GlassSwitch(
                value: _nfcDraft,
                onChanged: (v) => setState(() => _nfcDraft = v),
              ),
              onTap: () => setState(() => _nfcDraft = !_nfcDraft),
            ),
          ),
          const GlassFooter(
            'Optional. Leave both off and you tick it off yourself.',
          ),
        ],
      ],
    );
  }
}

/// The kinds of stake a habit can carry; one habit can have several.
enum _StakeKind { money, friends }

/// "Add a stake": the stake types to choose from, one row each, so a new
/// type is one more entry here.
class _StakeTypeSheet extends StatelessWidget {
  final List<_StakeKind> kinds;
  const _StakeTypeSheet({required this.kinds});

  static (IconData, String, String) _describe(_StakeKind kind) =>
      switch (kind) {
        _StakeKind.money => (
          Icons.attach_money_rounded,
          'Money',
          'Pay a charity you choose for each missed day',
        ),
        _StakeKind.friends => (
          Icons.campaign_outlined,
          'Tell my friends',
          'Friends you pick get a note in their inbox',
        ),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add a stake',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'What happens when you miss a day. Add as many as you like.',
              style: theme.textTheme.bodySmall?.copyWith(color: t.muted),
            ),
            const SizedBox(height: 12),
            Glass(
              child: Column(
                children: [
                  for (final (i, kind) in kinds.indexed) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 54),
                        child: Divider(height: 0.5, color: t.separator),
                      ),
                    Builder(
                      builder: (context) {
                        final (icon, title, subtitle) = _describe(kind);
                        return GlassRow(
                          leading: Icon(icon, color: t.accent),
                          title: title,
                          subtitle: subtitle,
                          onTap: () => Navigator.of(context).pop(kind),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The × that takes one stake off the habit.
class _RemoveButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _RemoveButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    // Its own node, so VoiceOver and TalkBack reach the × apart from the
    // row it sits in; otherwise its label and tap merge into the row's.
    container: true,
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      scale: 0.9,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(
          Icons.close_rounded,
          size: 20,
          color: GlassTokens.of(context).muted,
        ),
      ),
    ),
  );
}
