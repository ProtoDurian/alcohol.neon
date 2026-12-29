// The Details box and "Copy details" show on pichu only (owner's rule). With
// the real raichu (production) config, neither the inline card nor the full
// page offers them; the words and the main button stay.
import 'package:alcohol_neon/config/app_config.dart';
import 'package:alcohol_neon/config/landscape.dart';
import 'package:alcohol_neon/core/problem.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/widgets/error_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _crash = Problem(
  type: 'https://tools.ietf.org/html/rfc9110#section-15.6.1',
  title: 'An error occurred while processing your request.',
  status: 500,
  traceId: '00-eef1596eaf847f160beec0e3924cf5df-dddeebe3d1f5aa69-01',
  at: DateTime(2026, 12, 29, 9, 41),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AppConfig.current = await AppConfig.resolveForPackage(
      'cloud.durian.raichu.alcohol.neon.app',
    );
  });

  Future<void> pump(WidgetTester t, Widget body) => t.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: SafeArea(child: body)),
    ),
  );

  test('the config is raichu', () {
    expect(AppConfig.current.landscape, Landscape.raichu);
    expect(ErrorDetails.shown, isFalse);
  });

  testWidgets('inline card: no Details, no Copy details', (t) async {
    await pump(
      t,
      ListView(
        children: [
          ErrorCard(
            problem: _crash,
            screen: 'habit_editor',
            doing: 'save Run',
            onRetry: () {},
          ),
        ],
      ),
    );
    expect(find.text('Couldn’t save Run'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Details'), findsNothing);
    expect(find.text('Copy details'), findsNothing);
  });

  testWidgets('full page: no Details, no Copy details', (t) async {
    await pump(
      t,
      ErrorPage(
        problem: _crash,
        screen: 'quests',
        doing: 'open Quests',
        onRetry: () {},
      ),
    );
    expect(find.text('Couldn’t open Quests'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Details'), findsNothing);
    expect(find.text('Copy details'), findsNothing);
  });
}
