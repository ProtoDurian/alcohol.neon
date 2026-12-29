// The friend quest switch, end to end: pichu's zinc answers GET /Feature
// with quests on, so the real app's Friends tab is the quest home.
// Run it on the GitHub emulator: scripts/e2e/run-android.sh integration_test/quests_switch_test.dart
import 'package:alcohol_neon/config/quests_feature.dart';
import 'package:alcohol_neon/features/quest/quest_home_view.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/qa.dart';

void main() {
  final binding = initQaBinding();

  testWidgets('pichu turns quests on: Friends is the quest home', (
    tester,
  ) async {
    await launchSignedIn(tester);
    await openTab(tester, 'Friends');
    await waitFor(tester, find.byType(QuestHomeView));
    expect(QuestsFeature.instance.known, isTrue);
    expect(QuestsFeature.instance.value, isTrue);
    await screenshot(binding, tester, 'friends-quest-home');
  });
}
