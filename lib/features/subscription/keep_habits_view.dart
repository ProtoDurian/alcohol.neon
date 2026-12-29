import 'package:flutter/material.dart';

import '../../generated/zinc/models/downgrade_habit_res.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../habit/habit_picture.dart';
import 'billing_pages.dart';
import 'billing_widgets.dart';
import 'subscription_controller.dart';
import 'tier.dart';

/// Opens Keep N habits for the smaller plan that starts next.
Future<void> openKeepHabits(
  BuildContext context,
  SubscriptionController c,
) async {
  if (c.preview == null) await c.loadPreview();
  if (!context.mounted || c.preview == null) return;
  await showGlassModal<void>(context, (_) => KeepHabitsView(controller: c));
}

/// The first notice that a smaller plan has too few habit places: a sheet
/// over the screen the person was on. Screen 7.1.
Future<void> showKeepHabitsNotice(
  BuildContext context,
  SubscriptionController c,
) {
  final p = c.preview!;
  final max = p.habitsMax ?? 0;
  final have = p.habits?.length ?? 0;
  final name = tierLabel(c.comingTier ?? 'free');
  final day = c.status?.accessEndsAt ?? c.status?.renewsAt;
  return showGlassSheet<void>(
    context,
    (sheet) => _NoticeSheet(
      title: 'Choose $max habits to keep',
      body:
          '$name starts${day == null ? ' soon' : ' on ${dayMonth(day)}'}. '
          'You have $have habits.',
      more: 'The other ${have - max} will pause. Their streaks will end.',
      small: 'If you skip this, we keep your $max oldest.',
      onChoose: () {
        Navigator.pop(sheet);
        openKeepHabits(context, c);
      },
    ),
  );
}

class _NoticeSheet extends StatelessWidget {
  final String title, body, more, small;
  final VoidCallback onChoose;
  const _NoticeSheet({
    required this.title,
    required this.body,
    required this.more,
    required this.small,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const WispPicture(WispPose.sit, height: 172),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.muted, fontSize: 17),
            ),
            const SizedBox(height: 8),
            Text(more, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              small,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 16),
            PaperButton(label: 'Choose habits', onPressed: onChoose),
            BillingTextButton('Later', onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
  }
}

/// Keep N habits: pick which habits stay when the smaller plan starts; the
/// rest pause and their streaks end. Screen 7.2, then 7.3 once saved.
class KeepHabitsView extends StatefulWidget {
  final SubscriptionController controller;
  const KeepHabitsView({super.key, required this.controller});

  @override
  State<KeepHabitsView> createState() => _KeepHabitsViewState();
}

class _KeepHabitsViewState extends State<KeepHabitsView> {
  late final List<DowngradeHabitRes> _habits;
  late final Set<String> _oldest;
  late final Set<String> _longest;
  late Set<String> _keep;
  late final int _max;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.controller.preview!;
    _habits = [...?p.habits];
    _max = p.habitsMax ?? _habits.length;
    _keep = {
      for (final h in _habits)
        if (h.keep) h.habitId,
    };
    // zinc lists habits oldest first; its default keeps the oldest.
    _oldest = {for (final h in _habits.take(_max)) h.habitId};
    final byStreak = [..._habits]
      ..sort((a, b) => b.currentStreak.compareTo(a.currentStreak));
    _longest = {for (final h in byStreak.take(_max)) h.habitId};
  }

  bool _same(Set<String> s) => s.length == _keep.length && s.containsAll(_keep);

  void _toggle(String id) => setState(() {
    if (_keep.contains(id)) {
      _keep = {..._keep}..remove(id);
    } else if (_keep.length < _max) {
      _keep = {..._keep, id};
    }
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    final c = widget.controller;
    final problem = await c.keepHabits(_keep.toList());
    // It may have worked: reload first, and go on if zinc kept these.
    if (problem != null) await c.loadPreview();
    if (!mounted) return;
    setState(() => _saving = false);
    final saved = {
      for (final h in [...?c.preview?.habits])
        if (h.keep) h.habitId,
    };
    if (problem != null && !_same(saved)) {
      showErrorToast(
        context,
        problem,
        screen: 'keep_habits',
        doing: 'save your choices',
        onRetry: _save,
      );
      return;
    }
    final s = widget.controller.status;
    final day = s?.accessEndsAt ?? s?.renewsAt;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => BillingMessagePage(
          wisp: WispPose.cheer,
          happy: true,
          title: 'Choices saved',
          body: day == null
              ? 'You can change them until then.'
              : 'You can change them until ${dayMonth(day)}.',
          actions: [
            PaperButton(label: 'Done', onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final c = widget.controller;
    final name = tierLabel(c.comingTier ?? 'free');
    final day = c.status?.accessEndsAt ?? c.status?.renewsAt;
    final n = _keep.length;
    final off = _habits.length - n;
    final lose = _habits
        .where((h) => !_keep.contains(h.habitId) && h.currentStreak > 0)
        .length;
    return GlassPage(
      title: 'Keep $_max habits',
      modal: true,
      dock: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$off habit${off == 1 ? '' : 's'} will pause. '
            '$lose streak${lose == 1 ? '' : 's'} will end.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 10),
          PaperButton(
            label: 'Save choices',
            busy: _saving,
            onPressed: n == 0 ? null : _save,
          ),
          BillingTextButton('Later', onPressed: () => Navigator.pop(context)),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
          child: Text(
            '$name starts${day == null ? ' soon' : ' on ${dayMonth(day)}'}. '
            'Pick the habits you want to keep.',
            style: TextStyle(color: t.muted),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
            spacing: 8,
            children: [
              _Pill(
                'Oldest',
                on: _same(_oldest),
                onTap: () => setState(() => _keep = {..._oldest}),
              ),
              _Pill(
                'Longest streaks',
                on: _same(_longest),
                onTap: () => setState(() => _keep = {..._longest}),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  '$n of $_max picked',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                n == _max ? 'To swap, untick one' : 'Pick ${_max - n} more',
                style: TextStyle(color: t.muted),
              ),
            ],
          ),
        ),
        Glass(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              children: [
                for (final (i, h) in _habits.indexed) ...[
                  if (i > 0) Divider(height: 0.5, color: t.separator),
                  _HabitChoice(
                    habit: h,
                    on: _keep.contains(h.habitId),
                    onTap: () => _toggle(h.habitId),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Pill(this.label, {required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on ? t.accent : t.fill,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: t.separator),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: on ? t.onAccent : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitChoice extends StatelessWidget {
  final DowngradeHabitRes habit;
  final bool on;
  final VoidCallback onTap;
  const _HabitChoice({
    required this.habit,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final flame = theme.extension<Paper>()?.flame ?? t.accent;
    final s = habit.currentStreak;
    final task = habit.task ?? '';
    final (IconData? icon, String line, Color color) = on
        ? (s > 0
              ? (Icons.local_fire_department_rounded, '$s days', flame)
              : (null, 'No streak yet', t.muted))
        : (
            Icons.pause_circle_outline_rounded,
            s > 0 ? 'Pauses. $s-day streak ends' : 'Pauses',
            t.muted,
          );
    return Semantics(
      checked: on,
      button: true,
      label: '$task, $line',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          color: on ? null : t.track,
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            children: [
              HabitArt(shownPicture(null, task), size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task),
                    Row(
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 15, color: color),
                          const SizedBox(width: 3),
                        ],
                        Flexible(
                          child: Text(
                            line,
                            style: TextStyle(fontSize: 14, color: color),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                on
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: 27,
                color: on ? t.accent : t.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
