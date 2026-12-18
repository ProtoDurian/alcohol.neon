import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/friend_stake_repository.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../friends/friend_relation.dart';
import '../friends/friends_view.dart';
import '../strava/strava_settings.dart';
import 'flow_widgets.dart';
import 'habit_draft.dart';

/// The sheets New habit opens, one per question, as in the approved mockup.

const habitIdeas = <(String, IconData, Color)>[
  ('Walk for 10 minutes', Icons.directions_walk_rounded, Color(0xFF34D399)),
  ('Read 10 pages', Icons.menu_book_rounded, tileBlue),
  ('Drink water', Icons.water_drop_rounded, tileTeal),
];

/// "Habit ideas": pops the picked name.
Future<String?> pickHabitIdea(BuildContext context) => showFlowSheet<String>(
  context,
  title: 'Habit ideas',
  children: (sheet) => [
    const SizedBox(height: 12),
    FlowCard(
      children: [
        for (final (name, icon, color) in habitIdeas)
          FlowRow(
            tile: FlowTile(icon, color: color),
            title: name,
            onTap: () => Navigator.of(sheet).pop(name),
          ),
      ],
    ),
  ],
);

/// "Repeat": every day, weekdays, weekends or single days. Pops the days, or
/// null on Cancel.
Future<Set<String>?> pickRepeat(BuildContext context, Set<String> current) =>
    showGlassSheet<Set<String>>(context, (_) => _RepeatSheet(initial: current));

class _RepeatSheet extends StatefulWidget {
  final Set<String> initial;
  const _RepeatSheet({required this.initial});

  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  late final draft = HabitDraft()..days = {...widget.initial};

  static const _presets = <(String, Set<String>)>[
    (
      'Every day',
      {
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      },
    ),
    ('Weekdays', {'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'}),
    ('Weekends', {'Saturday', 'Sunday'}),
  ];

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final none = draft.days.isEmpty;
    return SheetBody(
      title: 'Repeat',
      children: [
        const SizedBox(height: 12),
        FlowCard(
          children: [
            for (final (label, days) in _presets)
              FlowRow(
                title: label,
                trailing: draft.daysLabel == label && !none
                    ? Icon(Icons.check_rounded, color: t.accent)
                    : const SizedBox.shrink(),
                onTap: () => setState(() => draft.days = {...days}),
              ),
          ],
        ),
        const FlowLabel('Or pick days'),
        Row(
          children: [
            for (final (key, label) in weekDays)
              Expanded(
                child: _DayButton(
                  label: label,
                  on: draft.days.contains(key),
                  onTap: () => setState(
                    () => draft.days.contains(key)
                        ? draft.days.remove(key)
                        : draft.days.add(key),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FlowButton(
          label: none ? 'Pick at least 1 day' : 'Done',
          onPressed: none ? null : () => Navigator.of(context).pop(draft.days),
        ),
      ],
    );
  }
}

class _DayButton extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _DayButton({
    required this.label,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.92,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          child: AnimatedContainer(
            duration: GlassMotion.of(context, GlassMotion.fast),
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? t.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                color: on ? t.onAccent : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A sheet's content with its title and Cancel, for sheets with state.
class SheetBody extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String cancelLabel;
  const SheetBody({
    super.key,
    required this.title,
    required this.children,
    this.cancelLabel = 'Cancel',
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      height: 1.2,
                    ),
                  ),
                ),
                FlowTextButton(
                  cancelLabel,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// What a time picker answered: a time, or null when cleared.
class TimeChoice {
  final TimeOfDay? time;
  const TimeChoice(this.time);
}

/// A clock wheel that opens at [current] or 9:00 AM. Saves only on Done
/// (OK on Android); Clear restores the default. Null on Cancel.
Future<TimeChoice?> pickFlowTime(
  BuildContext context, {
  required String title,
  required TimeOfDay? current,
  required String zone,
}) {
  final initial = current ?? const TimeOfDay(hour: 9, minute: 0);
  var picked = initial;
  return showFlowSheet<TimeChoice>(
    context,
    title: title,
    children: (sheet) => [
      FlowText('Times are in ${zoneCity(zone)} time.'),
      const SizedBox(height: 8),
      SizedBox(
        height: 200,
        child: CupertinoTheme(
          data: CupertinoThemeData(brightness: Theme.of(sheet).brightness),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.time,
            use24hFormat: MediaQuery.alwaysUse24HourFormatOf(sheet),
            initialDateTime: DateTime(2000, 1, 1, initial.hour, initial.minute),
            onDateTimeChanged: (d) =>
                picked = TimeOfDay(hour: d.hour, minute: d.minute),
          ),
        ),
      ),
      sheetGap,
      FlowButton(
        label: isCupertino(sheet) ? 'Done' : 'OK',
        onPressed: () => Navigator.of(sheet).pop(TimeChoice(picked)),
      ),
      sheetGap,
      FlowButton(
        label: 'Clear',
        alt: true,
        onPressed: () => Navigator.of(sheet).pop(const TimeChoice(null)),
      ),
    ],
  );
}

/// "Remind me": quick picks from the habit time, then Pick a time. Pops
/// `offset:N`, `custom` or `off`.
Future<String?> pickReminder(
  BuildContext context, {
  required HabitDraft draft,
  required String Function(TimeOfDay) format,
}) => showFlowSheet<String>(
  context,
  title: 'Remind me',
  children: (sheet) => [
    const SizedBox(height: 12),
    FlowCard(
      children: [
        if (draft.habitTime case final time?)
          for (final o in offsetsFor(time))
            FlowRow(
              title: offsetLabel(o),
              value: format(fromMinutes(minutesOf(time) - o)),
              onTap: () => Navigator.of(sheet).pop('offset:$o'),
            ),
        FlowRow(
          tile: const FlowTile(Icons.schedule_rounded),
          title: 'Pick a time',
          onTap: () => Navigator.of(sheet).pop('custom'),
        ),
      ],
    ),
    if (draft.reminder != null) ...[
      sheetGap,
      FlowButton(
        label: 'Turn off reminder',
        alt: true,
        onPressed: () => Navigator.of(sheet).pop('off'),
      ),
    ],
  ],
);

/// Notification access is blocked: pops true for Open settings, false to
/// carry on without reminders.
Future<bool?> askRemindersOff(BuildContext context) => showFlowSheet<bool>(
  context,
  title: 'Reminders are off',
  children: (sheet) => [
    const FlowText('Allow notifications for LazyTax to get reminders.'),
    const SizedBox(height: 16),
    FlowButton(
      label: 'Open settings',
      onPressed: () => Navigator.of(sheet).pop(true),
    ),
    sheetGap,
    FlowButton(
      label: 'Continue without reminders',
      alt: true,
      onPressed: () => Navigator.of(sheet).pop(false),
    ),
  ],
);

/// "Discard this habit?": true for Discard.
Future<bool> confirmDiscard(BuildContext context) async =>
    await showFlowSheet<bool>(
      context,
      title: 'Discard this habit?',
      children: (sheet) => [
        const FlowText('You’ll lose your answers.'),
        const SizedBox(height: 16),
        FlowButton(
          label: 'Keep editing',
          onPressed: () => Navigator.of(sheet).pop(false),
        ),
        sheetGap,
        FlowButton(
          label: 'Discard',
          remove: true,
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
      ],
    ) ??
    false;

/// "Choose your plan" for a locked proof: true for View plans.
Future<bool?> askPlans(BuildContext context) => showFlowSheet<bool>(
  context,
  title: 'Choose your plan',
  children: (sheet) => [
    const FlowText('Strava is included with Pro and Ultimate.'),
    const SizedBox(height: 16),
    FlowButton(
      label: 'View plans',
      onPressed: () => Navigator.of(sheet).pop(true),
    ),
  ],
);

/// "Connect Strava": true for Connect.
Future<bool?> askConnectStrava(BuildContext context) => showFlowSheet<bool>(
  context,
  title: 'Connect Strava',
  children: (sheet) => [
    const FlowText(
      'Let LazyTax check you in from your recorded activities. You can '
      'still check in by hand.',
    ),
    const SizedBox(height: 16),
    FlowButton(
      label: 'Connect Strava',
      onPressed: () => Navigator.of(sheet).pop(true),
    ),
  ],
);

/// "Which activities count?": pops the picked sport types (empty removes
/// Strava), or null on Cancel.
Future<List<String>?> pickSports(
  BuildContext context, {
  required List<String> options,
  required List<String> current,
}) => showGlassSheet<List<String>>(
  context,
  (_) => _SportsSheet(options: options, initial: current),
);

class _SportsSheet extends StatefulWidget {
  final List<String> options;
  final List<String> initial;
  const _SportsSheet({required this.options, required this.initial});

  @override
  State<_SportsSheet> createState() => _SportsSheetState();
}

class _SportsSheetState extends State<_SportsSheet> {
  late final Set<String> _picked = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return SheetBody(
      title: 'Which activities count?',
      children: [
        const FlowText('Any length counts. Pick at least 1.'),
        const SizedBox(height: 16),
        if (widget.options.isEmpty)
          const FlowText('Couldn’t read Strava’s activity types.')
        else
          FlowCard(
            children: [
              for (final s in widget.options)
                Semantics(
                  checked: _picked.contains(s),
                  child: FlowRow(
                    title: sportTypeLabel(s),
                    trailing: _picked.contains(s)
                        ? Icon(Icons.check_rounded, color: t.accent)
                        : const SizedBox.shrink(),
                    onTap: () => setState(
                      () => _picked.contains(s)
                          ? _picked.remove(s)
                          : _picked.add(s),
                    ),
                  ),
                ),
            ],
          ),
        sheetGap,
        FlowButton(
          label: 'Use activities',
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.of(context).pop([
                  for (final s in widget.options)
                    if (_picked.contains(s)) s,
                ]),
        ),
        if (widget.initial.isNotEmpty) ...[
          sheetGap,
          FlowButton(
            label: 'Remove Strava',
            remove: true,
            onPressed: () => Navigator.of(context).pop(<String>[]),
          ),
        ],
      ],
    );
  }
}

/// "Use an NFC tag": true to add, false to remove, null on Cancel.
Future<bool?> askNfcTag(BuildContext context, {required bool on}) =>
    showFlowSheet<bool>(
      context,
      title: 'Use an NFC tag',
      children: (sheet) => [
        const FlowText(
          'Link a sticker after you create this habit. You can still check '
          'in by hand.',
        ),
        const SizedBox(height: 16),
        FlowButton(
          label: 'Scan after creation',
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
        if (on) ...[
          sheetGap,
          FlowButton(
            label: 'Remove tag',
            remove: true,
            onPressed: () => Navigator.of(sheet).pop(false),
          ),
        ],
      ],
    );

/// "Amount per missed day": a number pad in cents, capped at US$10,000.
/// Pops the cents, 0 for Remove money, or null on Cancel.
Future<int?> pickStakeAmount(
  BuildContext context, {
  required int current,
  required bool hasMoney,
}) => showGlassSheet<int>(
  context,
  (_) => _AmountSheet(initial: current, hasMoney: hasMoney),
);

class _AmountSheet extends StatefulWidget {
  final int initial;
  final bool hasMoney;
  const _AmountSheet({required this.initial, required this.hasMoney});

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late int _cents = widget.initial;

  void _key(String k) {
    final next = switch (k) {
      'C' => 0,
      '⌫' => _cents ~/ 10,
      _ => _cents * 10 + int.parse(k),
    };
    // The pad stops at the cap: a digit that would pass it does nothing.
    if (next <= maxStakeCents) setState(() => _cents = next);
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SheetBody(
      title: 'Amount per missed day',
      children: [
        const FlowText('Enter US\$0.01 to US\$10,000. Type cents first.'),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _cents == 0 ? 'US\$ —' : usd(_cents),
              textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall?.copyWith(
                fontSize: 38,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final (i, v) in const [1, 5, 10, 20].indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _Key(
                  label: '\$$v',
                  small: true,
                  onTap: () => setState(() => _cents = v * 100),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 2.4,
          children: [
            for (final k in '123456789C0⌫'.characters)
              _Key(label: k, onTap: () => _key(k)),
          ],
        ),
        sheetGap,
        FlowButton(
          label: 'Choose a charity',
          onPressed: _cents == 0
              ? null
              : () => Navigator.of(context).pop(_cents),
        ),
        if (widget.hasMoney) ...[
          sheetGap,
          FlowButton(
            label: 'Remove money',
            remove: true,
            onPressed: () => Navigator.of(context).pop(0),
          ),
        ],
      ],
    );
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool small;
  const _Key({required this.label, required this.onTap, this.small = false});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: switch (label) {
      '⌫' => 'Delete',
      'C' => 'Clear',
      _ => label,
    },
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      scale: 0.94,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: GlassTokens.of(context).separator,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Text(label, style: TextStyle(fontSize: small ? 14 : 20)),
      ),
    ),
  );
}

/// "Tell my friends": accepted friends only, 1 to 20, nobody picked for you.
/// Pops the picked friends (empty removes them), or null on Cancel.
Future<List<FriendRes>?> pickStakeFriends(
  BuildContext context, {
  required FriendRepository repository,
  required String userId,
  required List<FriendRes> current,
}) => showGlassSheet<List<FriendRes>>(
  context,
  (_) => _FriendsSheet(repo: repository, userId: userId, initial: current),
);

class _FriendsSheet extends StatefulWidget {
  final FriendRepository repo;
  final String userId;
  final List<FriendRes> initial;
  const _FriendsSheet({
    required this.repo,
    required this.userId,
    required this.initial,
  });

  @override
  State<_FriendsSheet> createState() => _FriendsSheetState();
}

class _FriendsSheetState extends State<_FriendsSheet> {
  late final Set<String> _picked = {for (final f in widget.initial) f.userId};
  Result<List<FriendRes>>? _friends;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _friends = null);
    final res = await widget.repo.friends(widget.userId);
    if (mounted) setState(() => _friends = res);
  }

  Future<void> _invite() async {
    final share = await showFlowSheet<bool>(
      context,
      title: 'Invite a friend',
      children: (sheet) => [
        const FlowText(
          'Share a LazyTax invite. You can add them in Edit once they accept.',
        ),
        const SizedBox(height: 16),
        FlowButton(
          label: 'Share invite',
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
      ],
    );
    if (share != true || !mounted) return;
    final res = await widget.repo.createInvite(widget.userId);
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        await SharePlus.instance.share(
          ShareParams(text: 'Be my LazyTax friend: ${inviteLink(value.code)}'),
        );
      case Err(:final problem):
        showGlassToast(context, problem.displayMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    const max = FriendStakeRepository.maxWatchers;
    final friends = switch (_friends) {
      Ok(:final value) => value,
      _ => const <FriendRes>[],
    };
    return SheetBody(
      title: 'Tell my friends',
      children: [
        const FlowText(
          'They’ll see the habit name and missed date in their LazyTax '
          'inbox. They won’t see your amount or Strava activity.',
        ),
        FlowLabel('Accepted friends · ${_picked.length} of $max selected'),
        switch (_friends) {
          null => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          Err(:final problem) => FlowCard(
            children: [
              FlowRow(
                title: problem.displayMessage,
                value: 'Try again',
                onTap: _load,
              ),
            ],
          ),
          Ok(:final value) when value.isEmpty => const FlowText(
            'No accepted friends yet.',
            top: 0,
          ),
          Ok(:final value) => FlowCard(
            children: [
              for (final f in value)
                Builder(
                  builder: (context) {
                    final on = _picked.contains(f.userId);
                    final full = !on && _picked.length >= max;
                    return Semantics(
                      checked: on,
                      child: Opacity(
                        opacity: full ? 0.45 : 1,
                        child: FlowRow(
                          tile: FriendAvatar(f.username),
                          title: f.username,
                          trailing: on
                              ? Icon(Icons.check_rounded, color: t.accent)
                              : const SizedBox.shrink(),
                          onTap: full
                              ? null
                              : () => setState(
                                  () => on
                                      ? _picked.remove(f.userId)
                                      : _picked.add(f.userId),
                                ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        },
        const SizedBox(height: 12),
        FlowButton(
          label: 'Invite a friend',
          icon: Icons.add_rounded,
          alt: true,
          onPressed: _invite,
        ),
        const FlowText('You can add them in Edit once they accept.'),
        const SizedBox(height: 12),
        FlowButton(
          label: _picked.isEmpty ? 'Remove friends' : 'Use selected friends',
          onPressed: _picked.isEmpty && widget.initial.isEmpty
              ? null
              : () => Navigator.of(context).pop([
                  for (final f in friends)
                    if (_picked.contains(f.userId)) f,
                ]),
        ),
      ],
    );
  }
}

/// The habit limit: "You have 2 of 2 active habits." Pops `manage`, `plans`
/// or null for Back.
Future<String?> showHabitLimit(
  BuildContext context, {
  required int active,
  required int max,
}) => showFlowSheet<String>(
  context,
  title: 'Pause a habit or upgrade',
  cancelLabel: 'Back',
  children: (sheet) => [
    FlowText(
      'You have $active of $max active habits. Pause one or upgrade. '
      'Pausing a habit ends its streak.',
    ),
    const SizedBox(height: 16),
    FlowButton(
      label: 'Manage habits',
      onPressed: () => Navigator.of(sheet).pop('manage'),
    ),
    sheetGap,
    FlowButton(
      label: 'View plans',
      alt: true,
      onPressed: () => Navigator.of(sheet).pop('plans'),
    ),
  ],
);
