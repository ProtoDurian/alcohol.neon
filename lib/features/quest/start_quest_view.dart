import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/proof_repository.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/create_challenge_req.dart';
import '../../session/session_controller.dart';
import '../../session/timezone_preference.dart';
import '../../theme/glass.dart';
import '../../widgets/error_card.dart';
import '../habit/habit_picture.dart';
import '../subscription/plan_perks.dart';
import 'invite_sheet.dart';
import 'quest_glyph.dart';
import 'quest_page_view.dart';
import 'quest_scaffold.dart';
import 'quest_starters.dart';
import 'quest_style.dart';
import 'quest_wheel.dart';
import 'wisp_board.dart';

export 'quest_starters.dart' show goalText;

/// Every screen of Start a quest shares this route name, so the X closes the
/// whole flow at once.
const _flow = 'quest-create';

/// A Start a quest screen, closed together by [closeQuestFlow].
Route<T> questFlowRoute<T>(Widget page) => MaterialPageRoute<T>(
  settings: const RouteSettings(name: _flow),
  builder: (_) => page,
);

void closeQuestFlow(BuildContext context) =>
    Navigator.of(context).popUntil((r) => r.settings.name != _flow);

/// A Start a quest screen (the v5 mockup's `.P`): plain paper, the `.hd`
/// header with an optional round back button, a centred title and the close
/// X; [body] below with 18 at the sides; [dock] pinned to the bottom.
class _FlowFrame extends StatelessWidget {
  final String title;
  final bool back;
  final Widget body;
  final Widget? dock;
  final VoidCallback? onClose;
  const _FlowFrame({
    required this.body,
    this.title = '',
    this.back = false,
    this.dock,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    // Plain paper with its grain and no glows, as in the mockup: the flow is
    // for reading and choosing.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: QuestInk.of(context).bg,
        image: const DecorationImage(
          image: AssetImage('assets/brand/grain.png'),
          repeat: ImageRepeat.repeat,
          scale: 2,
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Padding(
          padding: EdgeInsets.only(top: pad.top),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                child: QuestSheetHeader(
                  title: title,
                  size: 17,
                  back: back ? () => Navigator.of(context).maybePop() : null,
                  close: onClose ?? () => closeQuestFlow(context),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
        bottomNavigationBar: dock == null
            ? null
            : Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  10,
                  16,
                  MediaQuery.viewInsetsOf(context).bottom > 0
                      ? 14
                      : (pad.bottom > 0 ? pad.bottom : 14),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [dock!],
                ),
              ),
      ),
    );
  }
}

/// A habit picture filling its box, from the top (`.art`, 50% 14%).
class _Art extends StatelessWidget {
  final String cover;
  final double? width, height;
  final double radius;
  final Alignment alignment;
  const _Art(
    this.cover, {
    this.width,
    this.height,
    this.radius = 0,
    this.alignment = const Alignment(0, -0.72),
  });

  @override
  Widget build(BuildContext context) {
    final sport = cover.startsWith('sport:');
    final key = sport ? null : shownPicture(cover, null);
    final Widget art = sport
        ? SvgPicture.asset(
            'assets/sport_art/${cover.substring(6)}.svg',
            fit: BoxFit.cover,
            alignment: alignment,
          )
        : key == defaultPictureKey
        ? LayoutBuilder(
            builder: (_, box) =>
                HabitArt(key!, size: box.biggest.shortestSide, radius: 0),
          )
        : SvgPicture.asset(
            pictureByKey(key)!.asset,
            fit: BoxFit.cover,
            alignment: alignment,
          );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(width: width, height: height, child: art),
      ),
    );
  }
}

/// Screen 1, "Tap a picture": ready-made quests ([questStarters]) under
/// "Type your own". A tap opens the quest, all filled in.
class StartQuestView extends StatelessWidget {
  const StartQuestView({super.key});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return _FlowFrame(
      body: ListView(
        padding: EdgeInsets.fromLTRB(18, 0, 18, bottom + 20),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'What will you do together?',
                        style: _T2.style(k),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Image.asset(
                  'assets/brand/wisp/wave.webp',
                  width: 74,
                  height: 82,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
          _OwnPill(
            onTap: () => Navigator.of(
              context,
            ).push(questFlowRoute<void>(const TypeHabitView())),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 171 / 169,
            children: [
              for (final s in questStarters)
                _StarterTile(
                  s,
                  onTap: () => Navigator.of(context).push(
                    questFlowRoute<void>(
                      QuestDraftView(
                        habit: s.habit,
                        cover: s.cover,
                        amount: s.amount,
                        unit: s.unit,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `.T2`: 29 semibold.
abstract final class _T2 {
  static TextStyle style(QuestInk k) => TextStyle(
    fontSize: 29,
    height: 1.18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.29,
    color: k.ink,
  );
}

/// `.own2`: the round "Type your own" pill.
class _OwnPill extends StatelessWidget {
  final VoidCallback onTap;
  const _OwnPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      button: true,
      label: 'Type your own',
      child: ExcludeSemantics(
        child: Pressable(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: k.glass,
              borderRadius: BorderRadius.circular(27),
              boxShadow: k.shadow,
            ),
            child: Row(
              children: [
                QuestGlyph(QuestGlyphKind.pen, size: 24, color: k.link),
                const SizedBox(width: 12),
                Text(
                  'Type your own',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: k.link,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.tl`: a starter's picture over its habit and goal.
class _StarterTile extends StatelessWidget {
  final QuestStarter starter;
  final VoidCallback onTap;
  const _StarterTile(this.starter, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final s = starter;
    final goal = s.amount != null && s.unit != null
        ? goalText(s.amount!, s.unit!)
        : 'Just do it';
    return Semantics(
      button: true,
      label: '${s.habit}, $goal',
      child: ExcludeSemantics(
        child: Pressable(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: k.glass,
              borderRadius: BorderRadius.circular(20),
              boxShadow: k.shadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Art(s.cover, height: 104),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 9, 14, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.habit,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 19,
                            height: 1.28,
                            fontWeight: FontWeight.w600,
                            color: k.ink,
                          ),
                        ),
                        Text(
                          goal,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            height: 1.28,
                            color: k.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Type your own": any habit, in the person's words. The app finds the
/// picture and a goal at the end ("Practise guitar 15 minutes").
class TypeHabitView extends StatefulWidget {
  const TypeHabitView({super.key});

  @override
  State<TypeHabitView> createState() => _TypeHabitViewState();
}

class _TypeHabitViewState extends State<TypeHabitView> {
  final _field = TextEditingController();

  @override
  void initState() {
    super.initState();
    _field.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _next() {
    final t = parseHabit(_field.text);
    if (t.habit.isEmpty) return;
    Navigator.of(context).push(
      questFlowRoute<void>(
        QuestDraftView(
          habit: t.habit,
          cover: t.cover,
          amount: t.amount,
          unit: t.unit,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final typed = _field.text.trim();
    final t = parseHabit(typed);
    return _FlowFrame(
      back: true,
      dock: QuestButton(
        'Looks good',
        onPressed: typed.isEmpty || t.habit.length > maxHabit ? null : _next,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('What is the habit?', style: _T2.style(k)),
            ),
            const SizedBox(height: 22),
            Expanded(
              child: TextField(
                controller: _field,
                autofocus: true,
                maxLines: null,
                maxLength: maxHabit + 40,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _next(),
                cursorColor: k.acc,
                cursorWidth: 2,
                style: TextStyle(
                  fontSize: 30,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: k.ink,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isCollapsed: true,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'Practise guitar 15 minutes',
                  hintStyle: TextStyle(
                    fontSize: 30,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: k.dash,
                  ),
                ),
              ),
            ),
            if (typed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 16),
                child: _MiniRow(
                  cover: t.cover,
                  title: t.habit,
                  sub: t.amount != null && t.unit != null
                      ? '${goalText(t.amount!, t.unit!)} a day'
                      : 'Just do it',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.mini` and `.see`: a 56 picture beside a title and a line.
class _MiniRow extends StatelessWidget {
  final String cover, title, sub;
  const _MiniRow({required this.cover, required this.title, required this.sub});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Art(
          cover,
          width: 56,
          height: 56,
          radius: 14,
          alignment: Alignment.center,
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: k.ink,
                ),
              ),
              Text(sub, style: TextStyle(fontSize: 17, color: k.ink)),
            ],
          ),
        ),
      ],
    );
  }
}

/// The numbers the How much? wheel offers for [unit], with [keep] added.
List<double> amountsFor(String unit, double? keep) {
  List<double> range(double from, double to, double step) => [
    for (var x = from; x <= to + 1e-9; x += step) (x * 100).round() / 100,
  ];
  final list = switch (unit) {
    'minutes' => [...range(1, 9, 1), ...range(10, 180, 5)],
    'hours' => range(0.5, 12, 0.5),
    'steps' => range(500, 30000, 500),
    'km' || 'mi' => range(0.5, 50, 0.5),
    'm' => range(100, 10000, 100),
    _ => range(1, 100, 1),
  };
  if (keep != null && !list.contains(keep)) {
    list
      ..add(keep)
      ..sort();
  }
  return list;
}

/// Where the wheel lands when the unit changes to [unit].
double defaultAmount(String unit) => switch (unit) {
  'minutes' => 20,
  'hours' => 1,
  'pages' => 10,
  'steps' => 5000,
  'glasses' => 8,
  'km' => 5,
  'mi' => 3,
  'm' => 800,
  _ => 1,
};

const lengthPresets = [7, 14, 21, 30, 45, 60, 90];

/// Screen 2, "It's ready": the quest card friends will see, all filled in.
/// Each blue word opens one small sheet; Details holds the rest.
class QuestDraftView extends StatefulWidget {
  final String habit, cover;
  final double? amount;
  final String? unit;

  /// Days and length to start from; a full quest's "Start my own" copies them.
  final List<String> days;
  final int length;
  const QuestDraftView({
    super.key,
    required this.habit,
    required this.cover,
    this.amount,
    this.unit,
    this.days = week,
    this.length = 30,
  });

  @override
  State<QuestDraftView> createState() => _QuestDraftViewState();
}

class _QuestDraftViewState extends State<QuestDraftView> {
  late String cover = widget.cover;
  late double? amount = widget.amount;
  late String? unit = widget.unit;
  late List<String> days = [...widget.days];
  late int length = widget.length;
  bool allowGrace = true;
  bool autoLetIn = true;
  bool allowNfc = true;
  bool allowStrava = false;
  late String activity = activityFor(widget.cover, widget.habit) ?? 'run';
  bool? shareDone;
  bool busy = false;
  Problem? createError;

  /// Whether the host's own plan has Strava; null until it loads.
  bool? planHasStrava;

  /// What Strava can prove (zinc's proof plugin `measures`).
  List<String> stravaMeasures = const ['done', 'time', 'distance'];

  String get habit => widget.habit;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Null only in screen previews, which have no session.
    final session = context.read<SessionController?>();
    final id = session?.userId;
    if (session == null || id == null) return;
    final pluginsCall = ProofRepository(session.auth.makeApiClient()).plugins();
    final now = await session.subscriptions.current(id);
    final plans = await session.subscriptions.plans();
    final plugins = await pluginsCall;
    if (!mounted) return;
    setState(() {
      if ((now, plans) case (Ok(value: final s), Ok(value: final all))) {
        final mine = all
            .where((p) => p.key?.toLowerCase() == s.tier?.toLowerCase())
            .firstOrNull;
        planHasStrava = mine != null && hasStrava(mine);
      }
      if (plugins case Ok(:final value)) {
        final m = value.where((p) => p.key == 'strava').firstOrNull?.measures;
        if (m != null) stravaMeasures = m;
      }
    });
  }

  bool get stravaCan => stravaMeasures.contains(measureOf(unit));

  String get goalWords =>
      amount != null && unit != null ? goalText(amount!, unit!) : 'just do it';

  Future<void> _create() async {
    final session = context.read<SessionController>();
    final id = session.userId;
    if (id == null || busy) return;
    setState(() {
      busy = true;
      createError = null;
    });
    final strava = allowStrava && stravaCan;
    final tz = await deviceTimezone();
    final repo = QuestRepository(session.auth.makeApiClient());
    // The quests there before, so a reload after no answer only takes a new
    // one as made. Unknown when this fails: then none is.
    final before = switch (await repo.list(id)) {
      Ok(:final value) => {for (final q in value) q.id},
      Err() => null,
    };
    var res = await repo.create(
      id,
      CreateChallengeReq(
        // No name: zinc names the quest after its task, cut to fit.
        cover: cover,
        habit: habit,
        goalAmount: amount,
        goalUnit: amount == null ? null : unit,
        activity: strava ? activity : null,
        daysOfWeek: days,
        lengthDays: length,
        allowNfc: allowNfc,
        allowStrava: strava,
        shareDone: strava ? shareDone : null,
        allowGrace: allowGrace,
        autoLetIn: autoLetIn,
        timezone: tz,
      ),
    );
    // No clear answer: it may have worked. Look for the new quest first.
    if (res case Err(
      :final problem,
    ) when before != null && (problem.noAnswer || problem.status >= 500)) {
      if (await repo.list(id) case Ok(:final value)) {
        final made = value
            .where(
              (q) =>
                  !before.contains(q.id) &&
                  q.status == 'waiting' &&
                  q.me.isHost &&
                  q.habit == habit &&
                  q.cover == cover &&
                  q.lengthDays == length,
            )
            .firstOrNull;
        if (made != null) res = Ok(made);
      }
    }
    if (!mounted) return;
    setState(() => busy = false);
    switch (res) {
      case Ok(:final value):
        HapticFeedback.mediumImpact();
        Navigator.of(
          context,
        ).pushReplacement(questFlowRoute<void>(QuestReadyView(quest: value)));
      case Err(:final problem):
        setState(() => createError = problem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return _FlowFrame(
      title: 'Your quest',
      back: true,
      dock: QuestButton('Create quest', busy: busy, onPressed: _create),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: k.glass,
              borderRadius: BorderRadius.circular(24),
              boxShadow: k.shadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  fit: StackFit.passthrough,
                  children: [
                    _Art(
                      cover,
                      height: 168,
                      alignment: const Alignment(0, -0.8),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: _PictureButton(onTap: _pictureSheet),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit,
                        style: TextStyle(
                          fontSize: 32,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.32,
                          color: k.ink,
                        ),
                      ),
                      _Line(
                        word: goalWords,
                        label: 'Goal',
                        onTap: _amountSheet,
                      ),
                      _Line(
                        word: daysText(days),
                        label: 'Days',
                        onTap: _daysSheet,
                      ),
                      _Line(
                        lead: 'for ',
                        word: '$length days',
                        label: 'Length',
                        onTap: _lengthSheet,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
            child: Text(
              'Tap a blue word to change it.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, height: 1.4, color: k.ink),
            ),
          ),
          Semantics(
            button: true,
            label: 'Details',
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _details,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, color: k.link, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Details',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            color: k.ink,
                          ),
                        ),
                      ),
                      const _Tile(Icons.task_alt_rounded),
                      if (allowNfc) ...[
                        const SizedBox(width: 6),
                        const _Tile(Icons.nfc_rounded),
                      ],
                      if (allowStrava && stravaCan) ...[
                        const SizedBox(width: 6),
                        const _Tile(Icons.directions_run_rounded, strava: true),
                      ],
                      if (allowGrace) ...[
                        const SizedBox(width: 6),
                        const _Tile(null, leaf: true),
                      ],
                      const SizedBox(width: 12),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: k.dash,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (createError case final e?) ...[
            const SizedBox(height: 14),
            ErrorCard(
              problem: e,
              screen: 'start_quest',
              doing: 'create your quest',
              thing: 'quest',
              onRetry: _create,
              onDismiss: () => setState(() => createError = null),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pictureSheet() async {
    final picked = await showQuestSheet<String>(
      context,
      title: 'Picture',
      close: true,
      children: (ctx) => [
        const SizedBox(height: 8),
        GridView.count(
          padding: EdgeInsets.zero,
          crossAxisCount: 4,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final key in habitPictureKeys)
              Semantics(
                button: true,
                selected: key == cover,
                label: pictureByKey(key)?.label ?? key,
                child: GestureDetector(
                  onTap: () => Navigator.of(ctx).pop(key),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: key == cover
                            ? QuestInk.of(ctx).acc
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: _Art(key, radius: 12, alignment: Alignment.center),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
    if (picked != null && mounted) setState(() => cover = picked);
  }

  /// How much? A number and a unit on a wheel, "a day" beside them.
  Future<void> _amountSheet() async {
    while (true) {
      if (!mounted) return;
      var u = unit ?? 'times';
      var a = amount ?? defaultAmount(u);
      final units = [...goalUnits, if (!goalUnits.contains(u)) u];
      final next = await showQuestSheet<String>(
        context,
        title: 'How much?',
        close: true,
        children: (ctx) => [
          StatefulBuilder(
            builder: (ctx, set) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                QuestWheel(
                  columns: [
                    WheelColumn<double>(
                      key: ValueKey(u),
                      label: 'Amount',
                      items: amountsFor(u, a),
                      value: a,
                      text: amountText,
                      onChanged: (x) => a = x,
                    ),
                    WheelColumn<String>(
                      label: 'Unit',
                      items: units,
                      value: u,
                      text: (x) => x,
                      onChanged: (x) => set(() {
                        u = x;
                        if (!amountsFor(x, null).contains(a)) {
                          a = defaultAmount(x);
                        }
                      }),
                    ),
                    const WheelFixed('a day'),
                  ],
                ),
                _Links([
                  ('Type my own', () => Navigator.of(ctx).pop('own')),
                  ('No amount', () => Navigator.of(ctx).pop('none')),
                ]),
                const SizedBox(height: 16),
                QuestButton(
                  'Done',
                  onPressed: () => Navigator.of(ctx).pop('done'),
                ),
              ],
            ),
          ),
        ],
      );
      if (!mounted) return;
      switch (next) {
        case 'done':
          setState(() {
            amount = a;
            unit = u;
          });
          return;
        case 'none':
          setState(() {
            amount = null;
            unit = null;
          });
          return;
        case 'own':
          final own = await _ownAmountSheet(a, u);
          if (own == null) continue;
          if (!mounted) return;
          setState(() {
            amount = own.$1;
            unit = own.$2;
          });
          return;
        default:
          return;
      }
    }
  }

  /// Type my own: any number, any word. Null when the person went back.
  Future<(double, String)?> _ownAmountSheet(double a, String u) async {
    final number = TextEditingController(text: amountText(a));
    final word = TextEditingController(text: u);
    final out = await showQuestSheet<(double, String)>(
      context,
      title: 'Type my own',
      close: true,
      back: () => Navigator.of(context).pop(),
      children: (ctx) => [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              SizedBox(
                width: 96,
                child: _BigField(
                  controller: number,
                  focused: false,
                  center: true,
                  keyboard: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _BigField(
                  controller: word,
                  autofocus: true,
                  maxLength: maxUnitLength,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        QuestButton(
          'Done',
          onPressed: () {
            final n = double.tryParse(number.text.trim().replaceAll(',', '.'));
            final w = word.text.trim();
            if (n == null || n <= 0 || n > maxGoal || w.isEmpty) return;
            final listed = goalUnits
                .where((g) => g.toLowerCase() == w.toLowerCase())
                .firstOrNull;
            Navigator.of(ctx).pop((n, listed ?? w));
          },
        ),
      ],
    );
    return out;
  }

  /// Which days? Seven round days and the days in words.
  Future<void> _daysSheet() async {
    var d = [...days];
    final done = await showQuestSheet<bool>(
      context,
      title: 'Which days?',
      close: true,
      children: (ctx) => [
        StatefulBuilder(
          builder: (ctx, set) {
            final k = QuestInk.of(ctx);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final w in week)
                        Semantics(
                          button: true,
                          selected: d.contains(w),
                          label: w,
                          child: ExcludeSemantics(
                            child: GestureDetector(
                              onTap: () => set(() {
                                HapticFeedback.selectionClick();
                                if (d.contains(w)) {
                                  if (d.length > 1) d.remove(w);
                                } else {
                                  d = [
                                    for (final x in week)
                                      if (d.contains(x) || x == w) x,
                                  ];
                                }
                              }),
                              child: Container(
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: d.contains(w)
                                      ? k.acc
                                      : k.dash.withValues(alpha: 0.18),
                                ),
                                child: Text(
                                  w.substring(0, 1),
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w600,
                                    color: d.contains(w) ? k.on : k.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 4),
                  child: Text(
                    _capital(daysText(d)),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: k.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                QuestButton(
                  'Done',
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
              ],
            );
          },
        ),
      ],
    );
    if (done == true && mounted) setState(() => days = d);
  }

  /// How long? A wheel of days, or any number from 3 to 365.
  Future<void> _lengthSheet() async {
    while (true) {
      if (!mounted) return;
      var n = length;
      final items = [...lengthPresets, if (!lengthPresets.contains(n)) n]
        ..sort();
      final next = await showQuestSheet<String>(
        context,
        title: 'How long?',
        close: true,
        children: (ctx) => [
          QuestWheel(
            columns: [
              WheelColumn<int>(
                label: 'Days',
                items: items,
                value: n,
                text: (x) => '$x',
                onChanged: (x) => n = x,
              ),
              const WheelFixed('days'),
            ],
          ),
          _Links([('Type my own', () => Navigator.of(ctx).pop('own'))]),
          const SizedBox(height: 16),
          QuestButton('Done', onPressed: () => Navigator.of(ctx).pop('done')),
        ],
      );
      if (!mounted) return;
      if (next == 'done') {
        setState(() => length = n);
        return;
      }
      if (next != 'own') return;
      final field = TextEditingController(text: '$n');
      final own = await showQuestSheet<int>(
        context,
        title: 'How long?',
        close: true,
        back: () => Navigator.of(context).pop(),
        children: (ctx) => [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: _BigField(
                    controller: field,
                    autofocus: true,
                    center: true,
                    keyboard: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  'days',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w600,
                    color: QuestInk.of(ctx).ink,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          QuestButton(
            'Done',
            onPressed: () {
              final x = int.tryParse(field.text.trim());
              if (x != null && x >= 3 && x <= 365) Navigator.of(ctx).pop(x);
            },
          ),
        ],
      );
      if (own == null) continue;
      if (mounted) setState(() => length = own);
      return;
    }
  }

  /// Details: grace days, auto let in, and how friends log. A method that
  /// can't measure the goal is greyed out with the reason.
  Future<void> _details() async {
    while (true) {
      if (!mounted) return;
      final next = await showQuestSheet<String>(
        context,
        title: 'Details',
        close: true,
        children: (ctx) => [
          StatefulBuilder(
            builder: (ctx, set) {
              final k = QuestInk.of(ctx);
              void change(VoidCallback f) {
                set(f);
                setState(() {});
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Row(
                    tile: const _Tile(null, leaf: true),
                    title: 'Grace days',
                    sub: 'Covers a missed day',
                    trailing: QuestSwitch(
                      label: 'Grace days',
                      value: allowGrace,
                      onChanged: (v) => change(() => allowGrace = v),
                    ),
                  ),
                  _Row(
                    divider: true,
                    tile: const _Tile(Icons.check_rounded),
                    title: 'Auto let people in',
                    trailing: QuestSwitch(
                      label: 'Auto let people in',
                      value: autoLetIn,
                      onChanged: (v) => change(() => autoLetIn = v),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 16, 0, 2),
                    child: Text(
                      'How you’ll log',
                      style: TextStyle(fontSize: 17, color: k.ink),
                    ),
                  ),
                  _Row(
                    tile: const _Tile(Icons.task_alt_rounded),
                    title: 'Check in',
                    trailing: Text(
                      'Always',
                      style: TextStyle(fontSize: 17, color: k.ink),
                    ),
                  ),
                  _Row(
                    divider: true,
                    tile: const _Tile(Icons.nfc_rounded),
                    title: 'NFC tag',
                    trailing: QuestSwitch(
                      label: 'NFC tag',
                      value: allowNfc,
                      onChanged: (v) => change(() => allowNfc = v),
                    ),
                  ),
                  _Row(
                    divider: true,
                    dim: !stravaCan,
                    tile: const _Tile(
                      Icons.directions_run_rounded,
                      strava: true,
                    ),
                    title: 'Strava',
                    sub: stravaCan
                        ? (allowStrava ? _sport(activity) : null)
                        : 'Can’t count $unit',
                    trailing: Opacity(
                      opacity: stravaCan ? 1 : 0.45,
                      child: QuestSwitch(
                        label: stravaCan ? 'Strava' : 'Strava, not available',
                        value: allowStrava && stravaCan,
                        onChanged: stravaCan
                            ? (v) {
                                if (v) {
                                  Navigator.of(ctx).pop('strava');
                                } else {
                                  change(() {
                                    allowStrava = false;
                                    shareDone = null;
                                  });
                                }
                              }
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  QuestButton('Done', onPressed: () => Navigator.of(ctx).pop()),
                ],
              );
            },
          ),
        ],
      );
      if (next != 'strava' || !mounted) return;
      final on = await _strava();
      if (on == null) return;
    }
  }

  /// Strava, from Details: which sport, and what ticks the day. Pro hosts
  /// then choose to share their done tick. True when turned on, false
  /// for back, null when closed.
  Future<bool?> _strava() async {
    while (true) {
      if (!mounted) return null;
      final next = await showQuestSheet<String>(
        context,
        title: 'Strava',
        close: true,
        back: () => Navigator.of(context).pop('back'),
        children: (ctx) {
          final k = QuestInk.of(ctx);
          final noun = _sport(activity).toLowerCase();
          final what = amount != null && unit != null
              ? '${goalText(amount!, unit!)} in 1 $noun'
              : '1 $noun';
          return [
            _Row(
              tile: _Art(
                _sportCover(activity),
                width: 52,
                height: 52,
                radius: 12,
                alignment: Alignment.center,
              ),
              title: _sport(activity),
              onTap: () => Navigator.of(ctx).pop('sport'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: k.dash,
                size: 24,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
              child: Text(
                '$what\nticks the day.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                  color: k.ink,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Pro friends sync. Others check in.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, height: 1.35, color: k.ink),
              ),
            ),
            const SizedBox(height: 16),
            QuestButton(
              'Turn on',
              onPressed: () => Navigator.of(ctx).pop('on'),
            ),
          ];
        },
      );
      if (!mounted) return null;
      switch (next) {
        case 'back':
          return false;
        case 'sport':
          final s = await _sportSheet();
          if (s != null && mounted) setState(() => activity = s);
          continue;
        case 'on':
          bool? share;
          if (planHasStrava == true) {
            share = await _shareTick();
            if (share == null) continue;
          }
          if (!mounted) return null;
          setState(() {
            allowStrava = true;
            shareDone = share;
          });
          return true;
        default:
          return null;
      }
    }
  }

  Future<String?> _sportSheet() => showQuestSheet<String>(
    context,
    title: 'Sport',
    close: true,
    children: (ctx) => [
      for (final (i, s) in const ['run', 'walk', 'ride', 'swim'].indexed)
        _Row(
          divider: i > 0,
          tile: _Art(
            _sportCover(s),
            width: 52,
            height: 52,
            radius: 12,
            alignment: Alignment.center,
          ),
          title: _sport(s),
          onTap: () => Navigator.of(ctx).pop(s),
          trailing: s == activity
              ? Icon(Icons.check_rounded, color: QuestInk.of(ctx).acc)
              : null,
        ),
    ],
  );

  /// Share your done tick? Friends see Done; only the host sees the run.
  Future<bool?> _shareTick() => showQuestSheet<bool>(
    context,
    title: 'Share your done tick?',
    close: true,
    children: (ctx) {
      final k = QuestInk.of(ctx);
      return [
        _Row(
          tile: const _Tile(Icons.visibility_rounded),
          title: 'Friends see',
          trailing: Text('Done', style: TextStyle(fontSize: 17, color: k.ink)),
        ),
        _Row(
          divider: true,
          tile: const _Tile(Icons.lock_rounded),
          title: 'Only you see',
          trailing: Text(
            'Your ${_sport(activity).toLowerCase()}',
            style: TextStyle(fontSize: 17, color: k.ink),
          ),
        ),
        const SizedBox(height: 16),
        QuestButton(
          'Share my done tick',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
        const SizedBox(height: 10),
        QuestButton(
          'Check in by hand',
          secondary: true,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
      ];
    },
  );
}

String _sport(String activity) => switch (activity) {
  'walk' => 'Walk',
  'ride' => 'Ride',
  'swim' => 'Swim',
  _ => 'Run',
};

String _sportCover(String activity) => switch (activity) {
  'walk' => 'sport:Walk',
  'ride' => 'sport:Cycle',
  'swim' => 'sport:Swim',
  _ => 'sport:Run',
};

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Screen 3 (`.inv`): the quest is made. Wisp's board, the quest, and one
/// big Invite button. The X, or back, closes the flow on the quest page.
class QuestReadyView extends StatefulWidget {
  final ChallengeRes quest;
  const QuestReadyView({super.key, required this.quest});

  @override
  State<QuestReadyView> createState() => _QuestReadyViewState();
}

class _QuestReadyViewState extends State<QuestReadyView> {
  late final QuestInvite invite = QuestInvite(
    context.read<SessionController>(),
    widget.quest,
  )..addListener(_changed);

  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    invite.load();
  }

  @override
  void dispose() {
    invite.dispose();
    super.dispose();
  }

  void _done() {
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.settings.name != _flow);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => QuestPageView(id: widget.quest.id),
      ),
    );
  }

  /// The confetti (`.bit`): x, y, turn in degrees, colour a/b/c.
  static const _bits = [
    (34.0, 60.0, 20.0, 'a'),
    (62.0, 178.0, -30.0, 'b'),
    (330.0, 66.0, 40.0, 'c'),
    (306.0, 196.0, 12.0, 'a'),
    (20.0, 250.0, 50.0, 'c'),
    (350.0, 262.0, -20.0, 'b'),
    (92.0, 24.0, -14.0, 'c'),
    (272.0, 22.0, 24.0, 'b'),
  ];

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final q = invite.quest;
    final open = invite.open;
    final ready = invite.url != null;
    final days = q.daysOfWeek ?? week;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _done();
      },
      child: _FlowFrame(
        onClose: _done,
        body: SingleChildScrollView(
          child: Stack(
            children: [
              for (final (x, y, turn, c) in _bits)
                Positioned(
                  left: x,
                  top: y,
                  child: Transform.rotate(
                    angle: turn * math.pi / 180,
                    child: Container(
                      width: 11,
                      height: 16,
                      decoration: BoxDecoration(
                        color: switch (c) {
                          'a' => const Color(0xFFFFC35C),
                          'b' => const Color(0xFFB3E3FF),
                          _ => const Color(0xFF8FBF6B),
                        },
                        borderRadius: c == 'c'
                            ? const BorderRadius.only(
                                topLeft: Radius.circular(2),
                                topRight: Radius.circular(12),
                                bottomRight: Radius.circular(2),
                                bottomLeft: Radius.circular(12),
                              )
                            : BorderRadius.circular(2),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x3314304A),
                            offset: Offset(0, 1),
                            blurRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  children: [
                    const WispBoard(width: 200),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 16),
                      child: HandText(
                        'Your quest is ready!',
                        size: 42,
                        align: TextAlign.center,
                      ),
                    ),
                    _MiniRow(
                      cover: q.cover ?? defaultPictureKey,
                      title: q.task ?? q.name ?? '',
                      sub:
                          '${_capital(daysText(days))} for ${q.lengthDays} days',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        dock: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              QuestButton(
                'Invite by message',
                leading: QuestGlyph(QuestGlyphKind.chat, size: 22, color: k.on),
                onPressed: ready ? () => invite.messages(context) : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (c) => QuestButton(
                        'Share',
                        secondary: true,
                        leading: QuestGlyph(
                          QuestGlyphKind.share,
                          size: 22,
                          color: k.ink,
                        ),
                        onPressed: ready ? () => invite.share(c) : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: QuestButton(
                      'Copy link',
                      secondary: true,
                      leading: QuestGlyph(
                        QuestGlyphKind.link,
                        size: 22,
                        color: k.ink,
                      ),
                      onPressed: ready ? () => invite.copy(context) : null,
                    ),
                  ),
                ],
              ),
              if (open.isNotEmpty) ...[
                const SizedBox(height: 16),
                Semantics(
                  button: true,
                  label: 'Ask friends',
                  child: ExcludeSemantics(
                    child: InkWell(
                      onTap: () => invite.ask(context),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 62),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: k.sep)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Ask friends',
                                style: TextStyle(
                                  fontSize: 18,
                                  height: 1.3,
                                  fontWeight: FontWeight.w600,
                                  color: k.ink,
                                ),
                              ),
                            ),
                            FaceRow(
                              [for (final f in open) Face(f.username)],
                              max: 3,
                              size: 42,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One line of the card: an optional lead word and a blue word to tap,
/// 46 tall (`.stx`, `.wrd`).
class _Line extends StatelessWidget {
  final String? lead;
  final String word, label;
  final VoidCallback onTap;
  const _Line({
    this.lead,
    required this.word,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final style = TextStyle(
      fontSize: 26,
      height: 1,
      fontWeight: FontWeight.w600,
      color: k.ink,
    );
    return Semantics(
      button: true,
      label: '$label: $word. Change',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            height: 46,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (lead != null) Text(lead!, style: style),
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: k.link.withValues(alpha: 0.45),
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      word,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(color: k.link),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `.bnr u`: the round pencil on the picture.
class _PictureButton extends StatelessWidget {
  final VoidCallback onTap;
  const _PictureButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      button: true,
      label: 'Change picture',
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: k.button2,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4D14304A),
                  offset: Offset(0, 2),
                  blurRadius: 6,
                ),
              ],
            ),
            child: Icon(Icons.edit_rounded, size: 18, color: k.ink),
          ),
        ),
      ),
    );
  }
}

/// `.pt`: a 32 rounded tile with an icon; [leaf] is the amber grace tile,
/// [strava] the orange one.
class _Tile extends StatelessWidget {
  final IconData? icon;
  final bool leaf, strava;
  const _Tile(this.icon, {this.leaf = false, this.strava = false});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final (bg, ink) = leaf
        ? (k.amber, k.amberInk)
        : strava
        ? (
            k.dark ? const Color(0xFFC93D00) : const Color(0xFFE04400),
            Colors.white,
          )
        : (
            k.dark ? const Color(0xFF215078) : const Color(0xFFD4EFFF),
            k.dark ? const Color(0xFFB3E3FF) : const Color(0xFF235B82),
          );
    return ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: leaf
            ? QuestGlyph(QuestGlyphKind.leaf, size: 20, color: ink)
            : Icon(icon, size: 20, color: ink),
      ),
    );
  }
}

/// `.L.pr`: a 66 tall sheet row: a tile, a title with an optional second
/// line, and something at the right.
class _Row extends StatelessWidget {
  final Widget tile;
  final String title;
  final String? sub;
  final Widget? trailing;
  final bool divider, dim;
  final VoidCallback? onTap;
  const _Row({
    required this.tile,
    required this.title,
    this.sub,
    this.trailing,
    this.divider = false,
    this.dim = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final row = Container(
      constraints: const BoxConstraints(minHeight: 66),
      decoration: BoxDecoration(
        border: divider ? Border(top: BorderSide(color: k.sep)) : null,
      ),
      child: Row(
        children: [
          Opacity(opacity: dim ? 0.5 : 1, child: tile),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: k.ink,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub!,
                    style: TextStyle(fontSize: 17, height: 1.35, color: k.ink),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    return onTap == null
        ? row
        : Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: row,
            ),
          );
  }
}

/// `.lks`: text links under a wheel, 34 apart.
class _Links extends StatelessWidget {
  final List<(String, VoidCallback)> links;
  const _Links(this.links);

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (i, (label, onTap)) in links.indexed) ...[
            if (i > 0) const SizedBox(width: 34),
            Semantics(
              button: true,
              label: label,
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: k.link,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// `.two3 .fld`: a 64 tall field; focused ones have the accent ring.
class _BigField extends StatelessWidget {
  final TextEditingController controller;
  final bool autofocus, center, focused;
  final TextInputType? keyboard;
  final int? maxLength;
  const _BigField({
    required this.controller,
    this.autofocus = false,
    this.center = false,
    this.focused = true,
    this.keyboard,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    OutlineInputBorder ring(bool on) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: on ? k.acc : k.sep, width: on ? 2 : 1),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboard,
      maxLength: maxLength,
      textAlign: center ? TextAlign.center : TextAlign.start,
      textInputAction: TextInputAction.done,
      cursorColor: k.acc,
      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600, color: k.ink),
      decoration: InputDecoration(
        counterText: '',
        filled: true,
        fillColor: k.glass,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 17,
        ),
        border: ring(false),
        enabledBorder: ring(false),
        focusedBorder: ring(true),
      ),
    );
  }
}
