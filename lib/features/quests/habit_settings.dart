import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/circle_repository.dart';
import '../../data/friend_repository.dart';
import '../../data/friend_stake_repository.dart';
import '../../data/proof_repository.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../nfc/link_tag_flow.dart';
import '../strava/strava_settings.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';

/// How I check in to a challenge habit.
enum QuestProof { checkIn, nfc, strava }

extension QuestProofLabel on QuestProof {
  String get label => switch (this) {
    QuestProof.checkIn => 'Check in',
    QuestProof.nfc => 'NFC tag',
    QuestProof.strava => 'Strava',
  };
}

/// My own settings for a challenge habit, before it exists: time, reminder,
/// proof and stake. Only my own misses can cost me money.
class HabitDraft extends ChangeNotifier {
  final String timezone;
  TimeOfDay time;
  bool remind = false;
  QuestProof proof = QuestProof.checkIn;

  /// Dollars per miss; 0 is no money stake.
  int amount = 0;
  String? charityId;
  String? charityName;

  /// Friends told when I miss (\"Tell my friends\"); never added
  /// automatically.
  List<UserRef> watchers = [];

  HabitDraft({
    required this.timezone,
    this.time = const TimeOfDay(hour: 12, minute: 15),
    this.charityId,
  });

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  String get stakeLabel {
    final parts = [
      if (amount > 0) '\$$amount to ${charityName ?? 'charity'} per miss',
      if (watchers.isNotEmpty)
        'Tell ${nameList([for (final w in watchers) w.username])}',
    ];
    return parts.isEmpty ? 'No stake' : parts.join(' · ');
  }

  String get timeText => hhmm(time.hour, time.minute);

  ChallengeHabitReq toReq() => ChallengeHabitReq(
    timezone: timezone,
    habitTime: timeText,
    notificationTime: remind ? timeText : null,
    stake: amount > 0 ? '$amount' : '0',
    charityId: amount > 0 ? charityId : null,
  );
}

/// Makes a draft for the signed-in user: the phone's time zone (locked once
/// sent) and their default charity.
HabitDraft newHabitDraft(BuildContext context) {
  final session = context.read<SessionController>();
  final draft = HabitDraft(
    timezone: session.config?.timezone ?? 'UTC',
    charityId: session.config?.defaultCharityId,
  );
  final id = draft.charityId;
  if (id != null && id.isNotEmpty) {
    session.charities.byId(id).then((res) {
      if (res case Ok(:final value)) {
        draft.update(() => draft.charityName = value.principal.name);
      }
    });
  }
  return draft;
}

/// \"Your habit\": habit time, personal reminder, proof and stake, then the
/// rule that only my own misses can cost money.
class HabitSettingsSection extends StatelessWidget {
  final HabitDraft draft;
  final String? tier;
  const HabitSettingsSection({super.key, required this.draft, this.tier});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) {
      final c = QuestColors.of(context);
      final place = zonePlace(draft.timezone);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GlassHeading('Your habit', large: true),
          QuestCard([
            GlassRow(
              leading: IconTile(Icons.schedule_rounded, c.green),
              title: 'Habit time',
              subtitle: '$place · Fixed until the end',
              value: draft.timeText,
              large: true,
              onTap: () async {
                final t = await pickQuestTime(context, draft.time);
                if (t != null) draft.update(() => draft.time = t);
              },
            ),
            GlassRow(
              leading: IconTile(Icons.notifications_none_rounded, c.green),
              title: 'Personal reminder',
              subtitle: draft.remind ? 'At your habit time' : 'Off',
              large: true,
              trailing: GlassSwitch(
                value: draft.remind,
                onChanged: (v) => draft.update(() => draft.remind = v),
              ),
            ),
            GlassRow(
              leading: IconTile(Icons.fingerprint_rounded, c.blue),
              title: 'Proof',
              subtitle: draft.proof.label,
              large: true,
              chevron: true,
              onTap: () => _pickProof(context),
            ),
            GlassRow(
              leading: IconTile(Icons.favorite_border_rounded, c.amber),
              title: 'Your stake',
              subtitle: draft.stakeLabel,
              large: true,
              chevron: true,
              onTap: () => showGlassSheet<void>(
                context,
                (_) => _StakeSheet(draft: draft),
              ),
            ),
          ]),
          QuestText(
            'Finish before midnight in $place, even when travelling. Only '
            'your own misses can cost you money.',
          ),
        ],
      );
    },
  );

  Future<void> _pickProof(BuildContext context) async {
    final c = QuestColors.of(context);
    final free = (tier ?? 'free').toLowerCase() == 'free';
    final pick = await showGlassSheet<QuestProof>(
      context,
      (ctx) => QuestSheet(
        title: 'How will you check in?',
        children: [
          QuestCard([
            for (final (p, icon, sub) in [
              (QuestProof.checkIn, Icons.task_alt_rounded, 'Tap once'),
              (QuestProof.nfc, Icons.nfc_rounded, 'Tap your sticker'),
              (
                QuestProof.strava,
                Icons.show_chart_rounded,
                free ? 'Pro or Ultimate' : 'Sync your walk',
              ),
            ])
              GlassRow(
                leading: IconTile(icon, c.green),
                title: p.label,
                subtitle: sub,
                large: true,
                trailing: draft.proof == p
                    ? Icon(Icons.check_rounded, color: c.green)
                    : null,
                onTap: () => Navigator.pop(ctx, p),
              ),
          ]),
        ],
      ),
    );
    if (pick == null || !context.mounted) return;
    if (pick == QuestProof.strava && free) {
      showGlassToast(
        context,
        'Strava needs Pro or Ultimate. You can still use Check in.',
      );
      return;
    }
    draft.update(() => draft.proof = pick);
  }
}

/// \"Your stake\": a donation per miss and \"Tell my friends\", both private.
class _StakeSheet extends StatefulWidget {
  final HabitDraft draft;
  const _StakeSheet({required this.draft});

  @override
  State<_StakeSheet> createState() => _StakeSheetState();
}

class _StakeSheetState extends State<_StakeSheet> {
  static const _amounts = [1, 2, 5];
  late final Future<Result<List<FriendRes>>> _friends = FriendRepository(
    context.read<SessionController>().auth.makeApiClient(),
  ).friends(context.read<SessionController>().userId ?? '');

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final c = QuestColors.of(context);
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) => QuestSheet(
        title: 'Your stake',
        cancel: false,
        children: [
          const QuestText('Only you can see these choices.'),
          Glass(
            child: Column(
              children: [
                GlassRow(
                  leading: IconTile(Icons.favorite_border_rounded, c.amber),
                  title: 'Donate',
                  subtitle: '${d.charityName ?? 'Your charity'} · Each miss',
                  large: true,
                  trailing: GlassSwitch(
                    value: d.amount > 0,
                    onChanged: d.charityId == null
                        ? null
                        : (v) => d.update(() => d.amount = v ? 2 : 0),
                  ),
                ),
                if (d.amount > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: QuestSegments(
                      labels: [for (final a in _amounts) '\$$a'],
                      selected: (i) => d.amount == _amounts[i],
                      onTap: (i) => d.update(() => d.amount = _amounts[i]),
                    ),
                  ),
                GlassRow(
                  leading: IconTile(Icons.group_outlined, c.green),
                  title: 'Tell my friends',
                  subtitle: 'Only friends you pick',
                  large: true,
                  trailing: GlassSwitch(
                    value: d.watchers.isNotEmpty,
                    onChanged: (v) =>
                        v ? null : d.update(() => d.watchers = []),
                  ),
                ),
                FutureBuilder(
                  future: _friends,
                  builder: (context, snap) {
                    final res = snap.data;
                    if (res is! Ok<List<FriendRes>>) {
                      return const SizedBox.shrink();
                    }
                    final friends = res.value.take(6).toList();
                    if (friends.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final f in friends)
                            GlassPill(
                              label: f.username,
                              on: d.watchers.any((w) => w.userId == f.userId),
                              onTap: () => d.update(() {
                                final u = UserRef(f.userId, f.username);
                                d.watchers = d.watchers.contains(u)
                                    ? (List.of(d.watchers)..remove(u))
                                    : [...d.watchers, u];
                              }),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          QuestNotice(text: d.stakeLabel),
          primaryButton('Done', () => Navigator.of(context).maybePop()),
        ],
      ),
    );
  }
}

/// A wheel in a sheet on iOS, the Material picker on Android.
Future<TimeOfDay?> pickQuestTime(
  BuildContext context,
  TimeOfDay initial,
) async {
  if (!isCupertino(context)) {
    return showTimePicker(context: context, initialTime: initial);
  }
  var picked = initial;
  final done = await showGlassSheet<bool>(
    context,
    (ctx) => QuestSheet(
      title: 'Habit time',
      cancel: false,
      children: [
        SizedBox(
          height: 200,
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.time,
            use24hFormat: MediaQuery.alwaysUse24HourFormatOf(ctx),
            initialDateTime: DateTime(2000, 1, 1, initial.hour, initial.minute),
            onDateTimeChanged: (d) =>
                picked = TimeOfDay(hour: d.hour, minute: d.minute),
          ),
        ),
        primaryButton('Done', () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  return done == true ? picked : null;
}

/// After the habit exists: tells the chosen friends and sets up the proof.
/// The habit already works with Check in, so a proof failure offers Retry or
/// Use Check in instead of undoing the join.
Future<void> finishHabitSetup(
  BuildContext context,
  HabitDraft draft,
  String habitId,
  String task,
) async {
  final session = context.read<SessionController>();
  final uid = session.userId ?? '';
  final api = session.auth.makeApiClient();
  if (draft.watchers.isNotEmpty) {
    await FriendStakeRepository(
      api,
    ).set(uid, habitId, [for (final w in draft.watchers) w.userId]);
  }
  while (draft.proof != QuestProof.checkIn) {
    if (!context.mounted) return;
    final ok = switch (draft.proof) {
      QuestProof.nfc => await runLinkTagFlow(
        context,
        habitId: habitId,
        habitName: task,
      ),
      QuestProof.strava =>
        await ProofRepository(api).bind(
              uid,
              habitId,
              pluginKey: stravaPluginKey,
              settings: encodeStravaSettings(
                taskNoun(task) == 'run' ? ['Run'] : ['Walk', 'Hike', 'Run'],
              ),
            )
            is Ok,
      QuestProof.checkIn => true,
    };
    if (ok || !context.mounted) return;
    final retry = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ProofFailedView()));
    if (retry != true) {
      draft.proof = QuestProof.checkIn;
      return;
    }
  }
}

/// \"Couldn’t link proof\": Retry, or keep the plain check-in.
class ProofFailedView extends StatelessWidget {
  const ProofFailedView({super.key});

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Proof',
    plain: true,
    children: [
      const QuestTitle('Couldn’t link proof'),
      const QuestText(
        'Your habit hasn’t changed. Try again or use a manual check.',
      ),
      primaryButton('Retry', () => Navigator.pop(context, true)),
      secondaryButton('Use Check in', () => Navigator.pop(context, false)),
    ],
  );
}
