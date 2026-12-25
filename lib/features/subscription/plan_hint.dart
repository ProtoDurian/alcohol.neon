import 'package:flutter/material.dart';

import '../../theme/colour_setting.dart';
import '../../widgets/paper_button.dart';
import '../visit/visit_controller.dart';
import 'billing_notices.dart';
import 'plan_perks.dart';
import 'plan_picker_view.dart';
import 'subscription_controller.dart';
import 'subscription_view.dart';
import 'tier.dart';

/// Which note Wisp leaves.
enum _Kind { upgrade, thanks }

/// A taped paper note from Wisp, under "Done today" once all of today's
/// habits are done (Today shows it only then):
/// - Free, after 7 days of use: what the next plan gives, from zinc's plan
///   data ("Pro gives you 15 habits and Strava."), with "See Pro" (Choose
///   a plan, or Subscription where the app can't sell) and "Not now". At
///   most once every 30 days; the second "Not now" ends it for good. Only
///   where zinc lets this phone sell or change plan.
/// - Pro and Ultimate: a thank-you, once per plan, closed with OK.
/// - Any other plan, or no answer from zinc: nothing.
/// It checks once per app launch.
class PlanHint extends StatefulWidget {
  /// The signed-in user, whose notes are saved apart from others'.
  final String user;

  /// The days this user opened the app ([VisitController.daysUsed]).
  final int daysUsed;

  /// Test seam: checks this controller instead of the session's.
  @visibleForTesting
  final SubscriptionController? controller;

  /// Test seam: the day to check for, instead of today.
  @visibleForTesting
  final DateTime? today;

  const PlanHint({
    super.key,
    required this.user,
    required this.daysUsed,
    this.controller,
    this.today,
  });

  // What the last check found, so Today's rebuilds don't check again.
  static _Kind? _shown;
  static SubscriptionController? _c;
  static bool _checked = false;

  @visibleForTesting
  static void reset() {
    _checked = false;
    _shown = null;
    _c = null;
  }

  @override
  State<PlanHint> createState() => _PlanHintState();
}

class _PlanHintState extends State<PlanHint> {
  @override
  void initState() {
    super.initState();
    if (widget.controller != null || !PlanHint._checked) {
      PlanHint._checked = true;
      _check();
    }
  }

  @override
  void didUpdateWidget(PlanHint old) {
    super.didUpdateWidget(old);
    // The visits load after Today on a cold start: check again once they
    // reach 7 days.
    if (old.daysUsed < 7 && widget.daysUsed >= 7 && PlanHint._shown == null) {
      _check();
    }
  }

  DateTime get _today => widget.today ?? DateTime.now();

  Future<void> _check() async {
    final user = widget.user;
    final c = widget.controller ?? subscriptionControllerFor(context);
    if (c == null) return;
    await c.loadStatus();
    final s = c.status;
    if (s == null) return;
    final memory = BillingNoticeMemory.instance;
    final tier = s.tier.toLowerCase();
    _Kind? kind;
    if (tier == 'free') {
      if (widget.daysUsed < 7 || !await memory.upgradeNote(user, _today)) {
        return;
      }
      // Whether this phone may sell, and the next plan's price list.
      await c.load();
      if (c.nextPlan == null || !(c.actions.canBuy || c.actions.changePlan)) {
        return;
      }
      kind = _Kind.upgrade;
    } else if ((tier == 'pro' || tier == 'ultimate') && s.hasAccess) {
      if (!await memory.thanksNote(user, tier, _today)) return;
      kind = _Kind.thanks;
    }
    PlanHint._c = c;
    if (mounted) setState(() => PlanHint._shown = kind);
  }

  void _close() => setState(() => PlanHint._shown = null);

  Future<void> _seePlans(SubscriptionController c) async {
    if (c.actions.canBuy) {
      await openPlanPicker(context, c, why: 'habits');
    } else {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const SubscriptionView()));
    }
    // A new plan: the upgrade note goes.
    await c.loadStatus();
    if (mounted && c.status?.tier.toLowerCase() != 'free') _close();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlanHint._c, kind = PlanHint._shown;
    if (c == null || kind == null) return const SizedBox.shrink();
    final user = widget.user;
    switch (kind) {
      case _Kind.upgrade:
        final next = c.nextPlan;
        if (next == null) return const SizedBox.shrink();
        final name = tierLabel(next.key ?? 'pro');
        final habits = next.habitsUnlimited || next.habitsMax == null
            ? 'unlimited habits'
            : '${next.habitsMax} habits';
        final strava =
            hasStrava(next) && !(c.plan != null && hasStrava(c.plan!));
        return _Note(
          title: 'Nice work today!',
          body:
              'You’re on the Free plan. $name gives you $habits'
              '${strava ? ' and Strava' : ''}.',
          button: PaperButton(
            label: 'See $name',
            expand: false,
            onPressed: () => _seePlans(c),
          ),
          link: _NotNow(
            onTap: () {
              BillingNoticeMemory.instance.upgradeNotNow(user, _today);
              _close();
            },
          ),
        );
      case _Kind.thanks:
        final tier = c.status?.tier.toLowerCase() ?? '';
        return _Note(
          title: 'Thank you!',
          body:
              'You’re on ${tierLabel(tier)} now. '
              'Your plan helps keep LazyTax going.',
          button: PaperButton(
            label: 'OK',
            kind: PaperButtonKind.secondary,
            expand: false,
            onPressed: () {
              BillingNoticeMemory.instance.thanksOk(user, tier);
              _close();
            },
          ),
        );
    }
  }
}

/// "Not now", a text link in the link colour, 44 high.
class _NotNow extends StatelessWidget {
  final VoidCallback onTap;
  const _NotNow({required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Center(
            widthFactor: 1,
            child: Text(
              'Not now',
              style: TextStyle(
                color: _paper(context).link,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Paper _paper(BuildContext context) {
  final theme = Theme.of(context);
  return theme.extension<Paper>() ??
      (theme.brightness == Brightness.dark ? Paper.skyDark : Paper.skyLight);
}

/// The note: paper with one big rounded corner, a little crooked, held by a
/// strip of sky tape; a Gaegu title, a line, the actions and "- Wisp" (Gaegu
/// has no en dash).
class _Note extends StatelessWidget {
  final String title;
  final String body;
  final Widget button;
  final Widget? link;
  const _Note({
    required this.title,
    required this.body,
    required this.button,
    this.link,
  });

  @override
  Widget build(BuildContext context) {
    final paper = _paper(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const radius = BorderRadius.only(
      topLeft: Radius.circular(5),
      topRight: Radius.circular(5),
      bottomLeft: Radius.circular(5),
      bottomRight: Radius.circular(26),
    );
    TextStyle hand(double size, Color color) => TextStyle(
      fontFamily: 'Gaegu',
      fontWeight: FontWeight.w700,
      fontSize: size,
      height: 1.05,
      letterSpacing: 0,
      wordSpacing: -0.18 * size,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Semantics(
        container: true,
        child: Transform.rotate(
          angle: -0.7 * 3.14159265 / 180,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: paper.glass,
                  borderRadius: radius,
                  border: Border(
                    top: BorderSide(
                      color: dark ? const Color(0x26FFFFFF) : Colors.white,
                    ),
                  ),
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
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 24, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: hand(30, paper.ink)),
                      const SizedBox(height: 5),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.4,
                          color: paper.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          button,
                          if (link case final link?) ...[
                            const SizedBox(width: 10),
                            link,
                          ],
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: ExcludeSemantics(
                              child: Text(
                                '- Wisp',
                                style: hand(22, paper.link),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: -11,
                left: 0,
                right: 0,
                child: Center(
                  child: Transform.rotate(
                    angle: -2 * 3.14159265 / 180,
                    child: ClipPath(
                      clipper: const _TapeEdges(),
                      child: SizedBox(
                        width: 92,
                        height: 23,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xB83D7099)
                                : const Color(0xB8B3E3FF),
                            image: const DecorationImage(
                              image: AssetImage('assets/brand/grain.png'),
                              repeat: ImageRepeat.repeat,
                              scale: 2,
                              opacity: 0.45,
                              alignment: Alignment.topLeft,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Torn tape: zigzag left and right edges, as the mockup clips it.
class _TapeEdges extends CustomClipper<Path> {
  const _TapeEdges();

  @override
  Path getClip(Size s) {
    double x(double p) => s.width * p / 100;
    double y(double p) => s.height * p / 100;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(x(3), y(18))
      ..lineTo(0, y(36))
      ..lineTo(x(3), y(54))
      ..lineTo(0, y(72))
      ..lineTo(x(3), s.height)
      ..lineTo(x(97), s.height)
      ..lineTo(s.width, y(80))
      ..lineTo(x(97), y(60))
      ..lineTo(s.width, y(40))
      ..lineTo(x(97), y(20))
      ..lineTo(s.width, 0)
      ..close();
  }

  @override
  bool shouldReclip(_TapeEdges old) => false;
}
