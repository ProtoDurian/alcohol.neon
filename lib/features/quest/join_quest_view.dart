import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/error_words.dart';
import '../../core/problem.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/join_preview_res.dart';
import '../../generated/zinc/models/join_req.dart';
import '../../generated/zinc/models/quest_summary_res.dart';
import '../../session/session_controller.dart';
import '../../session/timezone_preference.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/error_card.dart';
import '../habit/habit_picture.dart';
import '../subscription/subscription_view.dart';
import 'quest_glyph.dart';
import 'quest_page_view.dart';
import 'quest_scaffold.dart';
import 'quest_starters.dart';
import 'quest_style.dart';
import 'start_quest_view.dart';

/// "Share your done tick?": asked once per quest, for the host too, before
/// Strava may tick for them. True shares; false or closed checks in by hand.
Future<bool> showStravaConsent(BuildContext context) async {
  final yes = await showQuestSheet<bool>(
    context,
    title: '',
    children: (ctx) {
      final k = QuestInk.of(ctx);
      Widget row(String a, String b, {bool line = false}) => QuestSetRow(
        divider: line,
        label: Text(a),
        trailing: Text(b, style: TextStyle(fontSize: 15, color: k.muted)),
      );
      return [
        const Center(child: StravaMark(height: 22)),
        const SizedBox(height: 14),
        Text(
          'Share your done tick?',
          textAlign: TextAlign.center,
          style: QuestText.heading(k).copyWith(fontSize: 22),
        ),
        const SizedBox(height: 8),
        row('Friends see', 'Done / Not yet'),
        row('Only you see', 'Distance, pace, map', line: true),
        const SizedBox(height: 16),
        QuestButton(
          'Share my done tick',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
        const SizedBox(height: 12),
        QuestButton(
          'Check in by hand instead',
          secondary: true,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
      ];
    },
  );
  return yes ?? false;
}

/// The only place quests say "See plans": tapping Strava without it.
Future<void> showStravaProSheet(BuildContext context) => showQuestSheet<void>(
  context,
  title: '',
  children: (ctx) {
    final k = QuestInk.of(ctx);
    return [
      Center(child: Image.asset('assets/brand/wisp/sit.webp', width: 118)),
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          'Let Strava log your runs',
          textAlign: TextAlign.center,
          style: QuestText.heading(k),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 6, 0, 18),
        child: Text(
          'Comes with Pro',
          textAlign: TextAlign.center,
          style: QuestText.body(k),
        ),
      ),
      QuestButton(
        'See plans',
        onPressed: () {
          Navigator.of(ctx).pop();
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SubscriptionView()),
          );
        },
      ),
      QuestTextButton(
        'Keep checking in',
        onPressed: () => Navigator.of(ctx).pop(),
      ),
    ];
  },
);

/// An invite link opened in the app: what the quest is, who is in, and Join.
class JoinQuestView extends StatefulWidget {
  final String code;

  /// For screen previews: show this without loading.
  final JoinPreviewRes? preview;
  const JoinQuestView({super.key, required this.code, this.preview});

  @override
  State<JoinQuestView> createState() => _JoinQuestViewState();
}

class _JoinQuestViewState extends State<JoinQuestView> {
  late final SessionController? session = context.read<SessionController?>();
  JoinPreviewRes? p;
  Problem? error;
  bool busy = false;
  bool waiting = false;

  String get me => session?.userId ?? '';
  QuestRepository get repo => QuestRepository(session!.auth.makeApiClient());

  @override
  void initState() {
    super.initState();
    p = widget.preview;
    if (p == null) _load();
  }

  Future<void> _load() async {
    if (session == null) return;
    final res = await repo.preview(me, widget.code);
    if (!mounted) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          p = value;
          waiting = value.myStatus == 'asked';
        case Err(:final problem):
          error = problem;
      }
    });
    if (p?.myStatus == 'joined') _open(p!.quest.id);
  }

  void _open(String id) => Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(builder: (_) => QuestPageView(id: id)),
  );

  Future<void> join() async {
    final preview = p;
    if (preview == null || busy || session == null) return;
    bool? share;
    if (preview.quest.allowStrava && preview.canUseStrava) {
      share = await showStravaConsent(context);
      if (!mounted) return;
    }
    setState(() => busy = true);
    final res = await repo.join(
      me,
      JoinReq(
        code: widget.code,
        timezone: await deviceTimezone(),
        shareDone: share,
      ),
    );
    if (!mounted) return;
    switch (res) {
      case Ok(:final value):
        setState(() => busy = false);
        if (value.status == 'asked') {
          setState(() => waiting = true);
        } else {
          _open(value.challengeId);
        }
      case Err(:final problem):
        // Reload first: it may have worked (joined, or asked to join). The
        // page shows what the reload found either way: a quest that filled
        // while it was open now says so, instead of offering Join again.
        final again = await repo.preview(me, widget.code);
        if (!mounted) return;
        setState(() {
          busy = false;
          if (again case Ok(:final value)) {
            p = value;
            waiting = value.myStatus == 'asked';
          }
        });
        if (again case Ok(:final value)) {
          if (value.myStatus == 'joined') return _open(value.quest.id);
          if (value.myStatus == 'asked') return;
          // A full quest is not an error: the page now shows it is full.
          if (value.full) return;
        }
        await showErrorSheet(
          context,
          problem,
          screen: 'join_quest',
          doing: 'join',
          thing: 'quest',
          onRetry: join,
        );
    }
  }

  /// A copy of the full quest to start with their own friends: the same
  /// habit, picture, goal, days and length, all still changeable.
  void _startOwn(QuestSummaryRes q) => Navigator.of(context).push(
    questFlowRoute<void>(
      QuestDraftView(
        habit: q.habit ?? q.task ?? q.name ?? '',
        cover: q.cover ?? 'walk',
        amount: q.goalAmount,
        unit: q.goalAmount == null ? null : q.goalUnit,
        days: q.daysOfWeek ?? week,
        length: q.lengthDays,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final preview = p;
    if (preview == null) {
      final e = error;
      // An expired link or an ended quest: nothing to go back to.
      final gone = e != null && ErrorWords.of(e).scenario == ErrorScenario.gone;
      return QuestScaffold(
        title: '',
        children: [
          if (e == null) ...[
            const SizedBox(height: 120),
            const Center(child: AppLoader()),
          ] else
            ErrorPage(
              problem: e,
              screen: 'join_quest',
              doing: 'open this invite',
              thing: 'quest',
              onRetry: () {
                setState(() => error = null);
                _load();
              },
              actionLabel: gone ? 'Go to Today' : null,
              actions: {
                if (gone)
                  ErrorAction.goBack: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
              },
            ),
        ],
      );
    }
    final q = preview.quest;
    final inviter = preview.inviter.username ?? '';
    if (waiting) {
      return QuestScaffold(
        title: q.name ?? '',
        children: [
          const SizedBox(height: 60),
          QuestCard(
            child: Column(
              children: [
                Image.asset('assets/brand/wisp/nap.webp', width: 190),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '$inviter will let you in',
                    textAlign: TextAlign.center,
                    style: QuestText.heading(k),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    final faces = [
      for (final m in preview.members ?? const []) Face(m.username ?? ''),
    ];
    final everyDay = (q.daysOfWeek?.length ?? 7) == 7;
    // Full: not an error. Offer the same quest, to start with their friends.
    final full = preview.full;
    final strava = q.allowStrava && !full;
    return QuestScaffold(
      title: full ? q.name ?? '' : 'Join ${q.name ?? ''}',
      dock: full
          ? QuestButton('Start my own', onPressed: () => _startOwn(q))
          : QuestButton('Join', busy: busy, onPressed: join),
      children: [
        QuestCoverBanner(cover: q.cover ?? 'walk'),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
          child: HandText(
            '${q.task ?? q.name ?? ''}${everyDay ? ' a day' : ''}',
            size: 33,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${q.lengthDays} days',
                  style: QuestText.body(k).copyWith(fontSize: 16),
                ),
              ),
              FaceRow(faces, size: 30),
            ],
          ),
        ),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: QuestCard(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
              child: Column(
                children: [
                  Image.asset('assets/brand/wisp/wave.webp', height: 132),
                  const SizedBox(height: 12),
                  Text(
                    'This quest is full',
                    textAlign: TextAlign.center,
                    style: QuestText.heading(
                      k,
                    ).copyWith(fontSize: 24, height: 1.2),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Start the same one with your friends.',
                      textAlign: TextAlign.center,
                      style: QuestText.body(
                        k,
                      ).copyWith(fontSize: 18, height: 1.35, color: k.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (strava) ...[
          QuestCard(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: Column(
              children: [
                QuestSetRow(
                  leading: const QuestGlyph(QuestGlyphKind.today),
                  label: const Text('Check in'),
                  trailing: preview.canUseStrava
                      ? null
                      : const QuestGlyph(QuestGlyphKind.check, size: 26),
                ),
                QuestSetRow(
                  divider: true,
                  onTap: preview.canUseStrava
                      ? null
                      : () => showStravaProSheet(context),
                  label: const Align(
                    alignment: Alignment.centerLeft,
                    child: StravaMark(height: 14),
                  ),
                  trailing: preview.canUseStrava
                      ? const QuestGlyph(QuestGlyphKind.check, size: 26)
                      : const QuestLock('Pro'),
                ),
              ],
            ),
          ),
          if (!preview.canUseStrava)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 50),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: k.glass.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Check in counts the same',
                  style: QuestText.body(k).copyWith(fontSize: 16),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// The quest's picture across the top of Join, 362:168 like the mockup's
/// `.bnr`, showing the top of the art.
class QuestCoverBanner extends StatelessWidget {
  final String cover;
  const QuestCoverBanner({super.key, required this.cover});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final asset = cover.startsWith('sport:')
        ? 'assets/sport_art/${cover.substring(6)}.svg'
        : pictureByKey(cover)?.asset;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: k.shadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 362 / 168,
          child: asset != null && asset.endsWith('.svg')
              ? SvgPicture.asset(
                  asset,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.8),
                )
              : LayoutBuilder(
                  builder: (_, box) => HabitArt(
                    defaultPictureKey,
                    size: box.maxWidth,
                    radius: 0,
                  ),
                ),
        ),
      ),
    );
  }
}
