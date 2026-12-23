import 'package:flutter/material.dart';

import '../../theme/glass.dart';
import '../visit/visit_card.dart' show visitButterfly;

/// The looks the owner picks from; the losers go once one is picked.
enum WeekLook { dots, calendar, butterfly }

/// Today's header button for the perfect week, beside the inbox bell and in
/// the same round paper. No number: it opens the day sheet at the week.
class WeekButton extends StatelessWidget {
  @visibleForTesting
  static WeekLook look = WeekLook.dots;

  final VoidCallback onTap;
  const WeekButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: 'Your week',
        excludeSemantics: true,
        child: Glass(
          blur: true,
          soft: true,
          radius: const BorderRadius.all(Radius.circular(18)),
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: switch (look) {
                WeekLook.dots => const _Dots(),
                WeekLook.calendar => const Icon(
                  Icons.calendar_view_week_rounded,
                  size: 20,
                ),
                WeekLook.butterfly => const _CalendarButterfly(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Seven days in a row; today's dot is bigger and in the accent.
class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) {
    final ink =
        IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    final today = DateTime.now().weekday - 1;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 7; i++)
          Container(
            width: i == today ? 4.4 : 3,
            height: i == today ? 4.4 : 3,
            margin: const EdgeInsets.symmetric(horizontal: 0.7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == today ? GlassTokens.of(context).accent : ink,
            ),
          ),
      ],
    );
  }
}

/// A calendar page with the visit butterfly resting on its corner.
class _CalendarButterfly extends StatelessWidget {
  const _CalendarButterfly();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 1,
            child: Icon(Icons.calendar_today_rounded, size: 18),
          ),
          Positioned(
            right: -3,
            bottom: -2,
            child: Image(image: visitButterfly, width: 15, height: 15),
          ),
        ],
      ),
    );
  }
}
