import 'package:flutter/widgets.dart';

import 'feature_switch.dart';

/// Whether this landscape offers money stakes: a charge to a charity for
/// each missed day. Off hides the money stake and charity steps, the money
/// lines on Today, what is owed, and the card in Settings. Friends told
/// about a miss (accountability) stay either way. Off until zinc says on.
class StakesFeature extends FeatureSwitch {
  StakesFeature({super.directory}) : super('stakes');

  static final instance = StakesFeature();

  /// Whether money stakes are on now.
  static bool get on => instance.value;
}

/// The words used while money stakes are off, in one place so they are easy
/// to swap.
abstract final class NoStakeWords {
  /// The create-habit step and the Me section for friends told about a miss.
  static const accountability = 'Accountability';

  /// The middle of the sign-in tagline: "Prove it. Share it. Stick to it."
  static const tagline = 'Share it.';

  /// What a vacation does, on its own line and on the vacation card.
  static const vacationPause = 'Nothing is missed.';

  /// Vacations with none planned.
  static const vacationEmpty =
      'Pause every habit for a date range. Nothing is missed while you’re '
      'away.';

  /// Skips in the safety-net sheet.
  static const skips =
      'You choose these. Swipe a habit right, or tap its name, when you know '
      'you won’t do it today. It won’t break your streak. Limited to a '
      'monthly allowance.';

  /// Vacation in the safety-net sheet.
  static const vacationInfo =
      'Pause all habits for a date range, for longer breaks. No misses while '
      'a vacation is active. Tap Vacation to plan one.';

  /// Freezes in the safety-net sheet, for a balance with no policy yet.
  static const freezes =
      'Automatic. If you miss a scheduled day, a freeze is spent for you. '
      'Your streak stays safe. You earn them over time, and the cap grows as '
      'your streak grows.';
}

/// Puts [StakesFeature] above every route, so a screen that asks with
/// [StakesScope.on] redraws when zinc turns stakes on or off.
class StakesScope extends InheritedNotifier<StakesFeature> {
  StakesScope({super.key, StakesFeature? feature, required super.child})
    : super(notifier: feature ?? StakesFeature.instance);

  /// Whether money stakes are on; [context] redraws when that changes.
  /// Without a scope above (a lone screen in a test), the app-wide answer.
  static bool on(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<StakesScope>()
          ?.notifier
          ?.value ??
      StakesFeature.on;
}
