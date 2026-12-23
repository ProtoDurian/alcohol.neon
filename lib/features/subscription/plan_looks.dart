import 'package:flutter/material.dart';

import '../../generated/zinc/models/plan_res.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/wisp.dart';
import 'plan_perks.dart';
import 'tier.dart';

/// Wisp's move for a plan, the same on every subscription screen: Free naps,
/// Pro looks around, Ultimate crawls. All 3 share the crawling pose, so
/// moving between plans blends.
WispClip planClip(String? tier) => switch (tier) {
  'pro' => WispClip.lookAround,
  'ultimate' => WispClip.crawl,
  _ => WispClip.crawlNap,
};

/// Wisp's handwriting.
TextStyle handwriting(double size, {Color? color}) => TextStyle(
  fontFamily: 'Gaegu',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: 1.1,
  letterSpacing: 0,
  color: color,
);

bool _dark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// The note's lifted-paper shadow.
List<BoxShadow> _low(bool dark) => dark
    ? const [
        BoxShadow(
          color: Color(0x80000000),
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
      ];

/// A card's shadow.
List<BoxShadow> _card(bool dark) => dark
    ? const [
        BoxShadow(
          color: Color(0x45000000),
          offset: Offset(0, 1),
          blurRadius: 3,
        ),
        BoxShadow(
          color: Color(0x99000000),
          offset: Offset(0, 6),
          blurRadius: 16,
          spreadRadius: -8,
        ),
      ]
    : const [
        BoxShadow(
          color: Color(0x1414304A),
          offset: Offset(0, 1),
          blurRadius: 3,
        ),
        BoxShadow(
          color: Color(0x3814304A),
          offset: Offset(0, 5),
          blurRadius: 16,
          spreadRadius: -8,
        ),
      ];

/// A raised card for a table or a list of facts.
class PlanPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const PlanPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: GlassTokens.of(context).fill,
      borderRadius: BorderRadius.circular(22),
      boxShadow: _card(_dark(context)),
    ),
    child: child,
  );
}

/// The hand-drawn tick from Wisp's notes.
class HandTick extends StatelessWidget {
  final double size;
  final Color? color;
  const HandTick({super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _TickPainter(color ?? GlassTokens.of(context).accent),
  );
}

class _TickPainter extends CustomPainter {
  final Color color;
  _TickPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    canvas.scale(k);
    canvas.drawPath(
      Path()
        ..moveTo(4, 13.5)
        ..cubicTo(6, 14.7, 7.5, 16.5, 8.6, 18.8)
        ..cubicTo(11, 12.5, 14.5, 8, 20.5, 4.5),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.color != color;
}

class _DashPainter extends CustomPainter {
  final Color color;
  _DashPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final y = size.height - 0.75;
    for (double x = 0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, y), Offset(x + 4.5, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Your plan, as a note with Wisp lying on top: "You're on Pro!", the next
/// date, what the plan includes, and a P.S.
class PlanNote extends StatelessWidget {
  final String tier;
  final String title;
  final String? line;
  final List<String> perks;
  final String? ps;
  const PlanNote({
    super.key,
    required this.tier,
    required this.title,
    this.line,
    this.perks = const [],
    this.ps,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final paper = Theme.of(context).extension<Paper>();
    final dark = _dark(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(top: 84),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            decoration: BoxDecoration(
              color: paper?.glass ?? t.strongFill,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(5),
                topRight: Radius.circular(5),
                bottomRight: Radius.circular(26),
                bottomLeft: Radius.circular(5),
              ),
              boxShadow: _low(dark),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: handwriting(34, color: ink)),
                if (line != null)
                  Text(
                    line!,
                    style: TextStyle(fontSize: 15, height: 1.4, color: t.muted),
                  ),
                if (perks.isNotEmpty) const SizedBox(height: 12),
                for (final p in perks)
                  CustomPaint(
                    painter: _DashPainter(t.separator),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          const HandTick(size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(p, style: handwriting(25, color: ink)),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (ps != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    ps!,
                    style: handwriting(22, color: paper?.link ?? t.accent),
                  ),
                ],
              ],
            ),
          ),
          // Lies on the note's top edge, 25 px into it.
          Positioned(
            left: 44,
            top: 25 - 220 / WispPose.crawling.aspect,
            child: IgnorePointer(
              child: Wisp(planClip(tier), width: 220, semanticLabel: null),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pro and Ultimate side by side. Wisp lies on the [lit] card; [mine] gets
/// the "Your plan" tag. [lead] sits above the other card, so it never
/// touches Wisp. [price] null hides prices (a web plan's read-only list).
/// [onSelect] null makes the cards plain, not buttons.
class PlanCards extends StatelessWidget {
  final List<PlanRes> plans;
  final String? lit;
  final String? mine;
  final String? lead;
  final String? Function(PlanRes)? price;
  final ValueChanged<String>? onSelect;
  const PlanCards({
    super.key,
    required this.plans,
    required this.lit,
    this.mine,
    this.lead,
    this.price,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final litFirst = plans.isNotEmpty && plans.first.key == lit;
    return Padding(
      padding: const EdgeInsets.only(top: 84, bottom: 12),
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, p) in plans.indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: _card(context, p)),
                  ],
                ],
              ),
            ),
            if (lead != null)
              Positioned(
                top: 0,
                left: litFirst ? null : 0,
                right: litFirst ? 0 : null,
                width: (box.maxWidth - 10) / 2,
                child: FractionalTranslation(
                  translation: const Offset(0, -1),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                    child: Text(
                      lead!,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        color: t.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, PlanRes p) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final paper = theme.extension<Paper>();
    final glass = paper?.glass ?? t.strongFill;
    final pop = paper?.pop ?? t.highlight;
    final key = p.key ?? '';
    final on = key == lit;
    final name = tierLabel(key);
    final cost = price?.call(p);
    final dark = _dark(context);
    final ink = theme.colorScheme.onSurface;
    final tag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF215078) : const Color(0xFFD4EFFF),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        'Your plan',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: dark ? const Color(0xFFB3E3FF) : const Color(0xFF235B82),
        ),
      ),
    );
    final card = AnimatedContainer(
      duration: GlassMotion.of(context, GlassMotion.fast),
      padding: EdgeInsets.symmetric(
        horizontal: on ? 12.5 : 14,
        vertical: on ? 10.5 : 12,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: on ? t.accent : t.separator,
          width: on ? 2.5 : 1,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.3, 1],
          colors: [glass, on ? Color.lerp(glass, pop, 0.45)! : glass],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name, style: handwriting(27, color: ink)),
          if (price != null) ...[
            Text(
              cost ?? '…',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                height: 1.3,
              ),
            ),
            // The tag follows "a month" on its line, as in the mockup,
            // and wraps below it when the card is too narrow.
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('a month', style: TextStyle(fontSize: 14, color: t.muted)),
                if (key == mine) tag,
              ],
            ),
          ],
          if (key == mine && price == null)
            Padding(padding: const EdgeInsets.only(top: 6), child: tag),
        ],
      ),
    );
    final select = onSelect;
    final stack = Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        card,
        if (on)
          Positioned(
            top: 20 - 184 / WispPose.crawling.aspect,
            left: -60,
            right: -60,
            child: IgnorePointer(
              child: Center(
                child: Wisp(planClip(key), width: 184, semanticLabel: null),
              ),
            ),
          ),
        if (key != mine && price != null)
          Positioned(
            right: 11,
            top: 11,
            child: Icon(
              on
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 24,
              color: on ? t.accent : t.muted,
            ),
          ),
      ],
    );
    final label = [name, ?cost, if (key == mine) 'your plan'].join(', ');
    if (select == null) {
      return Semantics(label: label, excludeSemantics: true, child: stack);
    }
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(onTap: () => select(key), child: stack),
    );
  }
}

/// The plans side by side, with the [lit] plan's column lit. [why] bolds
/// the limit the person reached, such as `habits`.
class CompareCard extends StatelessWidget {
  final List<PlanRes> plans;
  final String? lit;
  final String? why;
  const CompareCard({super.key, required this.plans, this.lit, this.why});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final pop = theme.extension<Paper>()?.pop ?? t.highlight;
    final glow = pop.withValues(alpha: 0.42);
    final ink = theme.colorScheme.onSurface;
    final rows = compareRows(plans);
    Widget cell(Object v, int i, {bool header = false}) {
      final on = plans[i].key == lit;
      final Widget child = switch (v) {
        true => const HandTick(size: 20),
        false => const Text('–', style: TextStyle(fontSize: 15)),
        _ => Text(
          '$v',
          textAlign: TextAlign.center,
          style: header
              ? TextStyle(
                  fontSize: 14,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                  color: on ? ink : t.muted,
                  height: 1.2,
                )
              : TextStyle(
                  fontSize: 15,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                  color: on ? ink : null,
                ),
        ),
      };
      return Container(
        height: header ? 44 : 37,
        color: on ? glow : null,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: child,
      );
    }

    final last = plans.length - 1;
    return PlanPanel(
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(),
          for (var i = 0; i < plans.length; i++)
            i + 1: FixedColumnWidth(
              plans.length < 3 ? 86 : (i == last ? 76 : 60),
            ),
        },
        border: TableBorder(
          horizontalInside: BorderSide(color: t.separator, width: 0.5),
        ),
        children: [
          TableRow(
            children: [
              const SizedBox(height: 44),
              for (final (i, p) in plans.indexed)
                cell(tierLabel(p.key ?? ''), i, header: true),
            ],
          ),
          for (final r in rows)
            TableRow(
              children: [
                Container(
                  height: 37,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(
                    r.label,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: r.key == why
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
                for (final (i, v) in r.values.indexed) cell(v, i),
              ],
            ),
        ],
      ),
    );
  }
}

/// One fact in a [PlanPanel]: a tinted icon, a line and a small line.
class PlanFact extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  const PlanFact({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final dark = _dark(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF215078) : const Color(0xFFD4EFFF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 20,
                color: dark ? const Color(0xFFB3E3FF) : const Color(0xFF235B82),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 14, color: t.muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
