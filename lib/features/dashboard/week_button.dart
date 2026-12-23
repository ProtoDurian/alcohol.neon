import 'package:flutter/material.dart';

import '../../theme/glass.dart';

/// Today's header button for the perfect week: a calendar beside the inbox
/// bell, in the same round paper. No number: it opens the day sheet at the
/// week.
class WeekButton extends StatelessWidget {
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
        child: const Glass(
          blur: true,
          soft: true,
          radius: BorderRadius.all(Radius.circular(18)),
          child: SizedBox.square(
            dimension: 36,
            child: Icon(Icons.calendar_today_rounded, size: 20),
          ),
        ),
      ),
    );
  }
}
