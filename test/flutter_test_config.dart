import 'dart:async';

import 'package:alcohol_neon/config/stakes_feature.dart';

/// Tests run with money stakes on, as the app looked before the switch.
/// A test of the off state turns it off and back on in tearDown.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  StakesFeature.instance.answer(true);
  await testMain();
}
