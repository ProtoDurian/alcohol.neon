import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/habit_overview_habit_res.dart';
import '../../generated/zinc/models/history_date_res.dart';
import '../../session/session_controller.dart';
import '../dashboard/pencil_tick.dart';
import 'quest_copy.dart';
import 'quest_navigation.dart';
import 'quest_page_view.dart' show InARow, QuestRope;
import 'quest_style.dart';
import '../../services/widget_service.dart';

/// The home screen widget's quest: the one that needs you most (not done
/// yet, then the longest streak). Its name, streak number, faces and the
/// habit version its Check in button completes. Never distance or Strava.
Map<String, Object?>? questWidgetData(
  List<TodayQuestHabit> habits,
  Map<String, ChallengeRes> quests,
) {
  final rows =
      [
        for (final h in habits)
          if (quests[h.habit.challengeId] case final q?) (h: h, q: q),
      ]..sort((a, b) {
        if (a.h.done != b.h.done) return a.h.done ? 1 : -1;
        return b.q.streak.current.compareTo(a.q.streak.current);
      });
  if (rows.isEmpty) return null;
  final r = rows.first;
  final faces = questFaces(r.q);
  final shown = faces.length > 4 ? faces.take(3).toList() : faces;
  return {
    'id': r.q.id,
    'name': r.q.name ?? '',
    'streak': r.q.streak.current,
    'done': r.h.done,
    'versionId': r.h.habit.version.id,
    'faces': [
      for (final f in shown)
        {'l': FaceRing.letterOf(f.name), 'd': f.state == FaceState.done},
      if (faces.length > 4) {'l': '+${faces.length - 3}', 'd': false},
    ],
  };
}

/// One quest habit on Today, with whether it is done today.
typedef TodayQuestHabit = ({HabitOverviewHabitRes habit, bool done});

/// Quests on Today, above To do. One quest gets the big card with this
/// week's rope; two or more get one row each. No plan badge: quests are free.
class TodayQuests extends StatefulWidget {
  final List<TodayQuestHabit> habits;

  /// The dashboard's own check in, so a tag habit still opens the tag sheet.
  final Future<void> Function(HabitOverviewHabitRes) onCheck;
  const TodayQuests({super.key, required this.habits, required this.onCheck});

  @override
  State<TodayQuests> createState() => _TodayQuestsState();
}

class _TodayQuestsState extends State<TodayQuests> {
  Map<String, ChallengeRes> quests = const {};
  List<HistoryDateRes> history = const [];
  late final SessionController session = context.read<SessionController>();

  QuestRepository get repo => QuestRepository(session.auth.makeApiClient());
  String get me => session.userId ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TodayQuests old) {
    super.didUpdateWidget(old);
    // A check in here or elsewhere changes today's faces: load again.
    String key(List<TodayQuestHabit> h) =>
        [for (final x in h) '${x.habit.id}${x.done}'].join();
    if (key(old.habits) != key(widget.habits)) _load();
  }

  Future<void> _load() async {
    final res = await repo.list(me);
    if (!mounted) return;
    if (res case Ok(:final value)) {
      setState(() => quests = {for (final q in value) q.id: q});
      WidgetService.instance.syncQuest(questWidgetData(widget.habits, quests));
    }
    final ids = {for (final h in widget.habits) h.habit.challengeId};
    if (ids.length == 1 && ids.first != null) {
      final h = await repo.history(me, ids.first!);
      if (mounted && h is Ok) {
        setState(() => history = (h as Ok).value.dates ?? const []);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final h in widget.habits)
        if (quests[h.habit.challengeId] case final q?) (h: h, q: q),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    if (rows.length == 1) return _one(rows.first.h, rows.first.q);
    final k = QuestInk.of(context);
    return QuestCard.list(
      child: QuestRows(
        children: [
          for (final r in rows)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openQuest(context, r.q.id),
              child: Semantics(
                label: questRowLabel(r.q),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 76),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        QuestCover(cover: r.q.cover, habit: r.q.habit),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.q.name ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: QuestText.heading(k),
                              ),
                              const SizedBox(height: 5),
                              FaceRow(questFaces(r.q)),
                            ],
                          ),
                        ),
                        StreakNote(r.q.streak.current),
                        const SizedBox(width: 8),
                        _tick(r.h),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tick(TodayQuestHabit h) => Semantics(
    button: !h.done,
    label: h.done ? 'Done' : 'Check in',
    child: ExcludeSemantics(
      child: GestureDetector(
        onTap: h.done ? null : () => widget.onCheck(h.habit),
        child: PencilTick(
          shape: pencilShape(h.habit.id),
          tag: h.habit.proof == 'nfc',
          ink: h.done ? 1 : null,
          press: h.done ? 1 : 0,
        ),
      ),
    ),
  );

  Widget _one(TodayQuestHabit h, ChallengeRes q) {
    final k = QuestInk.of(context);
    return QuestCard(
      onTap: () => openQuest(context, q.id),
      child: Column(
        children: [
          Row(
            children: [
              QuestCover(cover: q.cover, habit: q.habit),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(q.name ?? '', style: QuestText.heading(k)),
                    if (q.task case final t?)
                      Text(t, style: QuestText.body(k).copyWith(fontSize: 16)),
                  ],
                ),
              ),
              _tick(h),
            ],
          ),
          const SizedBox(height: 8),
          QuestRope(history: history, today: q.me.today),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FaceRow(questFaces(q)),
                  ),
                ),
                InARow(q.streak.current),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
