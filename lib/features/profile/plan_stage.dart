import 'package:flutter/material.dart';

import '../../generated/zinc/models/plan_res.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/paper_button.dart';
import '../dashboard/day_sheet.dart' show SheetInk, sheetHand;
import '../subscription/hint_store.dart';
import '../subscription/plan_perks.dart';
import '../subscription/plan_picker_view.dart';
import '../subscription/subscription_controller.dart';
import '../subscription/tier.dart';

/// Me's plan stage, option E of the plan hint mockup: Wisp sits on the
/// profile card and holds up a paper sign with the plan's name. On Free,
/// after 7 days of use, Wisp asks "Want room for N habits?" with See Pro
/// (Choose a plan) and Not now; Pro and Ultimate get a thank-you and the
/// plan's perks. Numbers come from zinc's plans. An unknown plan shows the
/// card alone; where the app may not sell, Free shows only the sign.
class PlanStage extends StatefulWidget {
  /// The plan from zinc, already asked for by Me. Null: no plan to show.
  final SubscriptionController? controller;

  /// The profile card Wisp sits on.
  final Widget child;

  /// The person's name for the thank-you, or null.
  final String? name;

  /// Dates the app was used on, or null while unknown.
  final int? daysUsed;
  final HintStore store;
  final DateTime Function() now;

  const PlanStage({
    super.key,
    required this.controller,
    required this.child,
    required this.store,
    this.name,
    this.daysUsed,
    this.now = DateTime.now,
  });

  static const hintKey = 'me.seePro';

  /// Days of use before Free sees the hint.
  static const daysBeforeHint = 7;

  @override
  State<PlanStage> createState() => _PlanStageState();
}

class _PlanStageState extends State<PlanStage> {
  // Free's hint: asked once per screen, shown once zinc says the app may sell.
  bool _asked = false;
  bool _hint = false;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_changed);
    _ask();
  }

  @override
  void didUpdateWidget(PlanStage old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_changed);
      widget.controller?.addListener(_changed);
    }
    _ask();
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _ask();
  }

  String? get _tier {
    final t = widget.controller?.tier?.toLowerCase();
    return const ['free', 'pro', 'ultimate'].contains(t) ? t : null;
  }

  Future<void> _ask() async {
    final c = widget.controller;
    if (_asked || c == null || _tier != 'free') return;
    if ((widget.daysUsed ?? 0) < PlanStage.daysBeforeHint) return;
    _asked = true;
    if (!await widget.store.due(PlanStage.hintKey, widget.now())) return;
    await c.load();
    if (mounted && c.actions.canBuy && c.nextPlan != null) {
      setState(() => _hint = true);
    }
  }

  Future<void> _notNow() async {
    setState(() => _hint = false);
    await widget.store.notNow(PlanStage.hintKey, widget.now());
  }

  Future<void> _seePro() async {
    final c = widget.controller!;
    if (await openPlanPicker(context, c, why: 'habits')) {
      await c.loadStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tier = _tier;
    if (tier == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: widget.child,
      );
    }
    final c = widget.controller!;
    final say = switch (tier) {
      'free' => _hint ? _freeHint(context, c.nextPlan) : null,
      _ => _thanks(context, c.plan),
    };
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: _stage),
            widget.child,
          ],
        ),
        if (say != null) Positioned(left: 4, top: 4, width: 192, child: say),
        Positioned(right: 7, top: _stage - 120 - 58, child: PlanSign(tier)),
        const Positioned(
          right: 14,
          top: _stage + 7 - 149,
          width: 132,
          height: 149,
          child: IgnorePointer(
            child: Image(
              image: AssetImage('assets/brand/wisp/hold.webp'),
              fit: BoxFit.contain,
              alignment: Alignment.bottomCenter,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ],
    );
  }

  static const double _stage = 138;

  Widget _hand(BuildContext context, String text) => Text(
    text,
    style: sheetHand(
      25,
      color: Theme.of(context).colorScheme.onSurface,
    ).copyWith(height: 1.05),
  );

  Widget _freeHint(BuildContext context, PlanRes? next) {
    final room = next == null || next.habitsUnlimited || next.habitsMax == null
        ? 'Want room for more habits?'
        : 'Want room for ${next.habitsMax} habits?';
    final link =
        Theme.of(context).extension<Paper>()?.link ??
        GlassTokens.of(context).accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _hand(context, room),
        const SizedBox(height: 10),
        // Large text puts Not now under the button.
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              height: 40,
              child: PaperButton(
                label: 'See ${tierLabel(next?.key ?? 'pro')}',
                small: true,
                expand: false,
                onPressed: _seePro,
              ),
            ),
            Semantics(
              button: true,
              label: 'Not now',
              excludeSemantics: true,
              child: Pressable(
                onTap: _notNow,
                scale: 0.94,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        'Not now',
                        style: TextStyle(
                          color: link,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _thanks(BuildContext context, PlanRes? plan) {
    final name = widget.name;
    final perks = plan == null ? null : planLine(plan);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _hand(context, name == null ? 'Thank you!' : 'Thank you, $name!'),
        if (perks != null) ...[
          const SizedBox(height: 6),
          Text(
            perks,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: GlassTokens.of(context).muted,
            ),
          ),
        ],
      ],
    );
  }
}

/// [plan]'s perks in 1 line, from zinc's limits: "Up to 15 habits, 5 skips
/// a month and Strava."
String planLine(PlanRes plan) {
  final habits = plan.habitsUnlimited || plan.habitsMax == null
      ? 'No habit limit'
      : 'Up to ${plan.habitsMax} habit${plan.habitsMax == 1 ? '' : 's'}';
  final skips =
      '${plan.skipsMonthly} skip${plan.skipsMonthly == 1 ? '' : 's'} a month';
  return hasStrava(plan)
      ? '$habits, $skips and Strava.'
      : '$habits and $skips.';
}

/// The paper sign Wisp holds up: the plan's name in Wisp's hand on paper in
/// the plan's colour, tilted a little.
class PlanSign extends StatelessWidget {
  final String tier;
  const PlanSign(this.tier, {super.key});

  static const _radius = BorderRadius.only(
    topLeft: Radius.circular(4),
    topRight: Radius.circular(6),
    bottomRight: Radius.circular(5),
    bottomLeft: Radius.circular(7),
  );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (fill, ink) = switch ((tier, dark)) {
      ('pro', false) => (const Color(0xFFC6E8FC), const Color(0xFF235B82)),
      ('pro', true) => (const Color(0xFF215078), const Color(0xFFC9EBFF)),
      ('ultimate', false) => (const Color(0xFFFFDF9F), const Color(0xFF7C3D19)),
      ('ultimate', true) => (const Color(0xFF6B432C), const Color(0xFFFFD09A)),
      (_, false) => (const Color(0xFFFFFCF4), const Color(0xFF513523)),
      (_, true) => (const Color(0xFF48485C), const Color(0xFFFFF3E2)),
    };
    return Semantics(
      label: '${tierLabel(tier)} plan',
      excludeSemantics: true,
      child: Transform.rotate(
        angle: -2 * 3.141592653589793 / 180,
        child: Container(
          width: 146,
          height: 58,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: _radius,
            boxShadow: dark
                ? const [
                    BoxShadow(
                      color: Color(0x88000000),
                      offset: Offset(0, 2),
                      blurRadius: 4,
                    ),
                    BoxShadow(
                      color: Color(0xB3000000),
                      offset: Offset(0, 6),
                      blurRadius: 14,
                      spreadRadius: -5,
                    ),
                  ]
                : const [
                    BoxShadow(
                      color: Color(0x2414304A),
                      offset: Offset(0, 2),
                      blurRadius: 4,
                    ),
                    BoxShadow(
                      color: Color(0x5214304A),
                      offset: Offset(0, 5),
                      blurRadius: 12,
                      spreadRadius: -5,
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: _radius,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: Opacity(
                    opacity: 0.45,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        image: DecorationImage(
                          image: AssetImage('assets/brand/grain.png'),
                          repeat: ImageRepeat.repeat,
                          scale: 2,
                          alignment: Alignment.topLeft,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 1,
                  child: ColoredBox(color: SheetInk.of(context).rim),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: ink.withValues(alpha: 0.28),
                          width: 1.5,
                        ),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(3),
                          topRight: Radius.circular(5),
                          bottomRight: Radius.circular(4),
                          bottomLeft: Radius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(
                      tierLabel(tier),
                      maxLines: 1,
                      style: sheetHand(29, color: ink).copyWith(height: 1),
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
