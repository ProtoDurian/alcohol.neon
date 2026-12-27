import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/create_challenge_req.dart';
import '../../session/session_controller.dart';
import '../../session/timezone_preference.dart';
import '../habit/habit_picture.dart';
import '../subscription/plan_perks.dart';
import 'invite_sheet.dart';
import 'join_quest_view.dart' show showStravaConsent;
import 'quest_glyph.dart';
import 'quest_page_view.dart';
import 'quest_scaffold.dart';
import 'quest_style.dart';

/// One choice on the New quest screen: a habit ("Walk") or a sport ("Run"),
/// with the goal it starts with.
class QuestPick {
  final String label;

  /// The habit picture key, or "sport:Run" for a sport.
  final String cover;

  /// Strava's activity for a sport: run, walk, ride or swim.
  final String? activity;
  final double? amount;
  final String? unit;
  const QuestPick(
    this.label,
    this.cover, {
    this.activity,
    this.amount,
    this.unit,
  });
}

const habitPicks = [
  QuestPick('Walk', 'walk', amount: 20, unit: 'min'),
  QuestPick('Read', 'read', amount: 10, unit: 'min'),
  QuestPick('Water', 'water'),
];
const moreHabits = [
  QuestPick('Stretch', 'stretch', amount: 10, unit: 'min'),
  QuestPick('Meditate', 'meditate', amount: 10, unit: 'min'),
  QuestPick('Journal', 'journal'),
  QuestPick('Gym', 'gym', amount: 30, unit: 'min'),
  QuestPick('Study', 'study', amount: 30, unit: 'min'),
  QuestPick('Sleep early', 'sleep'),
];
const sportPicks = [
  QuestPick('Run', 'sport:Run', activity: 'run', amount: 1, unit: 'km'),
  QuestPick('Walk', 'sport:Walk', activity: 'walk', amount: 2, unit: 'km'),
  QuestPick('Ride', 'sport:Cycle', activity: 'ride', amount: 5, unit: 'km'),
];
const moreSports = [
  QuestPick('Swim', 'sport:Swim', activity: 'swim', amount: 20, unit: 'min'),
];

/// Covers in the Name and cover sheet, in the mockup's order.
const questCovers = [
  'walk',
  'sport:Run',
  'sport:Cycle',
  'sport:Swim',
  'stretch',
  'read',
  'water',
  'meditate',
  'journal',
  'gym',
];

const lengthPresets = [7, 14, 21, 30, 45, 60, 90];
const _week = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "20 min", "1 km", "2.5 mi".
String goalText(double amount, String unit) {
  final n = amount == amount.roundToDouble()
      ? amount.toInt().toString()
      : amount.toStringAsFixed(1);
  return '$n $unit';
}

/// New quest: one screen, all filled in. Next makes the quest and opens the
/// invite sheet; the quest starts when the first friend joins.
class StartQuestView extends StatefulWidget {
  const StartQuestView({super.key});

  @override
  State<StartQuestView> createState() => _StartQuestViewState();
}

class _StartQuestViewState extends State<StartQuestView> {
  bool sport = false;
  QuestPick pick = habitPicks.first;
  double? amount = 20;
  String? unit = 'min';
  List<String> days = _week;
  int length = 30;
  bool allowNfc = true;
  bool allowStrava = false;
  bool allowGrace = true;
  String? name;
  String? cover;
  bool busy = false;

  /// Whether the user's own plan has Strava; null until it loads.
  bool? planHasStrava;

  @override
  void initState() {
    super.initState();
    _loadPlan();
  }

  Future<void> _loadPlan() async {
    // Null only in screen previews, which have no session.
    final session = context.read<SessionController?>();
    final id = session?.userId;
    if (session == null || id == null) return;
    final now = await session.subscriptions.current(id);
    final plans = await session.subscriptions.plans();
    if (!mounted) return;
    if ((now, plans) case (Ok(value: final s), Ok(value: final all))) {
      final mine = all
          .where((p) => p.key?.toLowerCase() == s.tier?.toLowerCase())
          .firstOrNull;
      setState(() => planHasStrava = mine != null && hasStrava(mine));
    }
  }

  String get task => amount != null && unit != null
      ? '${pick.label} ${goalText(amount!, unit!)}'
      : pick.label;

  String get shownName => name ?? task;
  String get shownCover => cover ?? pick.cover;

  void choose(QuestPick p) {
    HapticFeedback.selectionClick();
    setState(() {
      pick = p;
      amount = p.amount;
      unit = p.unit;
      cover = null;
      allowStrava = p.activity != null;
      allowNfc = p.activity == null;
    });
  }

  void setSport(bool on) {
    if (on == sport) return;
    setState(() => sport = on);
    choose(on ? sportPicks.first : habitPicks.first);
  }

  Future<void> next() async {
    final session = context.read<SessionController>();
    final id = session.userId;
    if (id == null || busy) return;
    final strava = allowStrava && pick.activity != null;
    // Ask once per quest, for the host too, when Strava can tick for them.
    bool? share;
    if (strava && planHasStrava == true) {
      share = await showStravaConsent(context);
      if (!mounted) return;
    }
    setState(() => busy = true);
    final tz = await deviceTimezone();
    final res = await QuestRepository(session.auth.makeApiClient()).create(
      id,
      CreateChallengeReq(
        name: shownName,
        cover: shownCover,
        habit: pick.label,
        goalAmount: amount,
        goalUnit: unit,
        activity: pick.activity,
        daysOfWeek: days,
        lengthDays: length,
        allowNfc: allowNfc,
        allowStrava: strava,
        shareDone: share,
        allowGrace: allowGrace,
        autoLetIn: true,
        timezone: tz,
      ),
    );
    if (!mounted) return;
    setState(() => busy = false);
    switch (res) {
      case Ok(:final value):
        final nav = Navigator.of(context);
        nav.pushReplacement(
          MaterialPageRoute<void>(builder: (_) => QuestPageView(id: value.id)),
        );
        // The invite sheet opens on the new quest's page.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = nav.context;
          if (ctx.mounted) showInviteSheet(ctx, value);
        });
      case Err(:final problem):
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(problem.title)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final picks = sport ? sportPicks : habitPicks;
    final more = sport ? moreSports : moreHabits;
    final inMore = more.contains(pick);
    final everyDay = days.length == 7;
    return QuestScaffold(
      title: 'New quest',
      dock: QuestButton('Next', busy: busy, onPressed: next),
      children: [
        QuestCoverBanner(cover: shownCover),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                Expanded(child: HandText(shownName, size: 33)),
                IconButton(
                  tooltip: 'Name and cover',
                  onPressed: _nameSheet,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: const QuestGlyph(QuestGlyphKind.pen, size: 22),
                ),
              ],
            ),
          ),
        ),
        QuestSegment(
          labels: const ['Habit', 'Sport'],
          selected: sport ? 1 : 0,
          onChanged: (i) => setSport(i == 1),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in [...picks, if (inMore) pick])
              QuestChip(
                p.label,
                selected: p == pick,
                leading: QuestCover(cover: p.cover, size: 38),
                onTap: () => choose(p),
              ),
            QuestChip('More', onTap: () => _moreSheet(more)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Tile(
                big: amount != null && unit != null
                    ? goalText(amount!, unit!)
                    : 'Once',
                small: everyDay ? 'a day' : '${days.length} days a week',
                label: 'Goal',
                onTap: _goalSheet,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Tile(
                big: '$length',
                small: 'days',
                label: 'Length',
                onTap: _lengthSheet,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        QuestCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          child: Column(
            children: [
              QuestSetRow(
                label: const Text('How to log'),
                onTap: _logSheet,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const QuestGlyph(QuestGlyphKind.today),
                    if (allowNfc) ...[
                      const SizedBox(width: 10),
                      const QuestGlyph(QuestGlyphKind.nfc),
                    ],
                    if (allowStrava) ...[
                      const SizedBox(width: 10),
                      const StravaMark(height: 12),
                    ],
                    const SizedBox(width: 10),
                    Icon(Icons.chevron_right_rounded, color: k.dash, size: 22),
                  ],
                ),
              ),
              QuestSetRow(
                divider: true,
                label: const Text('Grace days'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const QuestGlyph(QuestGlyphKind.leaf),
                    const SizedBox(width: 10),
                    QuestSwitch(
                      label: 'Grace days',
                      value: allowGrace,
                      onChanged: (v) => setState(() => allowGrace = v),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _moreSheet(List<QuestPick> more) async {
    final p = await showQuestSheet<QuestPick>(
      context,
      title: sport ? 'Sports' : 'Habits',
      children: (ctx) => [
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final p in more)
              QuestChip(
                p.label,
                selected: p == pick,
                leading: QuestCover(cover: p.cover, size: 38),
                onTap: () => Navigator.of(ctx).pop(p),
              ),
          ],
        ),
        const SizedBox(height: 18),
      ],
    );
    if (p != null) choose(p);
  }

  Future<void> _goalSheet() async {
    var a = amount, u = unit;
    var d = [...days];
    final units = sport ? const ['km', 'mi', 'min'] : const ['min'];
    await showQuestSheet<void>(
      context,
      title: 'Goal',
      children: (ctx) => [
        StatefulBuilder(
          builder: (ctx, set) {
            final step = u == 'min'
                ? 5.0
                : (u == 'km' || u == 'mi' ? 0.5 : 1.0);
            void bump(double by) => set(() {
              u ??= units.first;
              a = ((a ?? 0) + by).clamp(step, 1000).toDouble();
            });
            final everyDay = d.length == 7;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Round('−', 'Less', () => bump(-step)),
                      const SizedBox(width: 16),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 112),
                        child: HandText(
                          a != null && u != null ? goalText(a!, u!) : 'Once',
                          size: 56,
                          align: TextAlign.center,
                        ),
                      ),
                      const SizedBox(width: 16),
                      _Round('+', 'More', () => bump(step)),
                    ],
                  ),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    for (final x in units)
                      QuestChip(
                        x,
                        selected: u == x,
                        onTap: () => set(() {
                          if (u != x) a = x == 'min' ? 20 : 1;
                          u = x;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    QuestChip(
                      'Every day',
                      selected: everyDay,
                      onTap: () => set(() => d = [..._week]),
                    ),
                    QuestChip(
                      'Pick days',
                      selected: !everyDay,
                      onTap: () =>
                          set(() => d = everyDay ? [..._week.take(5)] : d),
                    ),
                  ],
                ),
                if (!everyDay) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final w in _week)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: QuestChip(
                              w.substring(0, 1),
                              center: true,
                              selected: d.contains(w),
                              onTap: () => set(() {
                                if (d.contains(w)) {
                                  if (d.length > 1) d.remove(w);
                                } else {
                                  d = [
                                    for (final x in _week)
                                      if (d.contains(x) || x == w) x,
                                  ];
                                }
                              }),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                QuestButton('Done', onPressed: () => Navigator.of(ctx).pop()),
              ],
            );
          },
        ),
      ],
    );
    if (!mounted) return;
    setState(() {
      amount = a;
      unit = a == null ? null : u;
      days = d;
    });
  }

  Future<void> _lengthSheet() async {
    final n = await showQuestSheet<int>(
      context,
      title: 'How many days?',
      children: (ctx) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 20),
          child: GridView.count(
            padding: EdgeInsets.zero,
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final p in lengthPresets)
                QuestChip(
                  '$p',
                  center: true,
                  minHeight: 56,
                  selected: p == length,
                  style: QuestText.hand(QuestInk.of(ctx), 28),
                  onTap: () => Navigator.of(ctx).pop(p),
                ),
              Semantics(
                button: true,
                label: 'Your own number',
                child: QuestChip(
                  '',
                  center: true,
                  minHeight: 56,
                  selected: !lengthPresets.contains(length),
                  leading: const QuestGlyph(QuestGlyphKind.pen, size: 22),
                  onTap: () async {
                    final own = await _ownLength(ctx);
                    if (own != null && ctx.mounted) Navigator.of(ctx).pop(own);
                  },
                ),
              ),
            ],
          ),
        ),
        QuestButton('Done', onPressed: () => Navigator.of(ctx).pop()),
      ],
    );
    if (n != null && mounted) setState(() => length = n);
  }

  Future<int?> _ownLength(BuildContext ctx) {
    final field = TextEditingController(text: '$length');
    return showQuestSheet<int>(
      ctx,
      title: 'How many days?',
      children: (c) => [
        const SizedBox(height: 16),
        _Field(
          controller: field,
          keyboard: TextInputType.number,
          hint: '3 to 365',
        ),
        const SizedBox(height: 18),
        QuestButton(
          'Done',
          onPressed: () {
            final n = int.tryParse(field.text.trim());
            if (n != null && n >= 3 && n <= 365) Navigator.of(c).pop(n);
          },
        ),
      ],
    );
  }

  Future<void> _logSheet() async {
    var nfc = allowNfc, strava = allowStrava;
    final canStrava = pick.activity != null;
    await showQuestSheet<void>(
      context,
      title: 'How to log',
      children: (ctx) => [
        StatefulBuilder(
          builder: (ctx, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 6),
              const QuestSetRow(
                leading: SizedBox(
                  width: 26,
                  child: QuestGlyph(QuestGlyphKind.today),
                ),
                label: Text('Check in'),
                trailing: QuestSwitch(
                  label: 'Check in',
                  value: true,
                  locked: true,
                ),
              ),
              QuestSetRow(
                divider: true,
                leading: const SizedBox(
                  width: 26,
                  child: QuestGlyph(QuestGlyphKind.nfc),
                ),
                label: const Text('NFC tag'),
                trailing: QuestSwitch(
                  label: 'NFC tag',
                  value: nfc,
                  onChanged: (v) => set(() => nfc = v),
                ),
              ),
              if (canStrava)
                QuestSetRow(
                  divider: true,
                  label: Row(
                    children: [
                      const Flexible(child: StravaMark(height: 14)),
                      if (planHasStrava != true) ...[
                        const SizedBox(width: 8),
                        const QuestLock('Pro'),
                      ],
                    ],
                  ),
                  trailing: QuestSwitch(
                    label: 'Strava',
                    value: strava,
                    onChanged: (v) => set(() => strava = v),
                  ),
                ),
              const SizedBox(height: 14),
              QuestButton('Done', onPressed: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      ],
    );
    if (!mounted) return;
    setState(() {
      allowNfc = nfc;
      allowStrava = strava && canStrava;
    });
  }

  Future<void> _nameSheet() async {
    final field = TextEditingController(text: shownName);
    var c = shownCover;
    await showQuestSheet<void>(
      context,
      title: 'Name and cover',
      children: (ctx) => [
        StatefulBuilder(
          builder: (ctx, set) {
            final k = QuestInk.of(ctx);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                _Field(controller: field, hint: task, maxLength: 40),
                const SizedBox(height: 16),
                GridView.count(
                  padding: EdgeInsets.zero,
                  crossAxisCount: 5,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final x in questCovers)
                      Semantics(
                        button: true,
                        selected: x == c,
                        label: 'Cover',
                        child: GestureDetector(
                          onTap: () => set(() => c = x),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: x == c ? k.acc : Colors.transparent,
                                width: 3,
                              ),
                            ),
                            padding: const EdgeInsets.all(2),
                            child: LayoutBuilder(
                              builder: (_, box) =>
                                  QuestCover(cover: x, size: box.maxWidth),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                QuestButton('Done', onPressed: () => Navigator.of(ctx).pop()),
              ],
            );
          },
        ),
      ],
    );
    if (!mounted) return;
    final typed = field.text.trim();
    setState(() {
      name = typed.isEmpty || typed == task ? null : typed;
      cover = c == pick.cover ? null : c;
    });
  }
}

/// The mockup's `.cov`: the cover picture across the screen, 104 tall.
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
      height: 104,
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: k.shadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: asset != null && asset.endsWith('.svg')
            ? SvgPicture.asset(
                asset,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.36),
              )
            : HabitArt(defaultPictureKey, size: 104, radius: 0),
      ),
    );
  }
}

/// The mockup's `.tile`: a big hand number over a small word.
class _Tile extends StatelessWidget {
  final String big, small, label;
  final VoidCallback onTap;
  const _Tile({
    required this.big,
    required this.small,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      button: true,
      label: '$label: $big $small',
      child: ExcludeSemantics(
        child: QuestCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              FittedBox(child: HandText(big, size: 40)),
              const SizedBox(height: 4),
              Text(small, style: QuestText.body(k).copyWith(fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The mockup's `.num .rd`: a 52 square minus or plus key.
class _Round extends StatelessWidget {
  final String text, label;
  final VoidCallback onTap;
  const _Round(this.text, this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: k.button2,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(color: k.button2Edge, offset: const Offset(0, 1.5)),
                const BoxShadow(
                  color: Color(0x3314304A),
                  offset: Offset(0, 2),
                  blurRadius: 6,
                ),
              ],
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w600,
                color: k.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mockup's `.fld.f1`: a 50 tall field with the accent ring.
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final int? maxLength;
  const _Field({
    required this.controller,
    this.hint,
    this.keyboard,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final ring = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: k.acc, width: 2),
    );
    return TextField(
      controller: controller,
      autofocus: true,
      keyboardType: keyboard,
      maxLength: maxLength,
      textInputAction: TextInputAction.done,
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: k.ink),
      decoration: InputDecoration(
        counterText: '',
        hintText: hint,
        filled: true,
        fillColor: k.glass,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: ring,
        enabledBorder: ring,
        focusedBorder: ring,
      ),
    );
  }
}
