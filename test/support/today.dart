import 'package:flutter_test/flutter_test.dart';

/// Shows the habits Today keeps under its closed "Done today" (or "Finished
/// today") row, when it has any. A habit checked off a moment ago takes
/// about a second to move there, so this waits for that first.
Future<void> openDoneToday(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1300));
  await tester.pumpAndSettle();
  final header = find.bySemanticsLabel(RegExp('^(Done|Finished) today'));
  if (header.evaluate().isEmpty) return;
  await tester.ensureVisible(header);
  await tester.tap(header);
  await tester.pumpAndSettle();
}
