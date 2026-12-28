import 'package:alcohol_neon/features/quest/wisp_board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Wisp must hold the blackboard: the bottom twig runs through both paws,
/// and Wisp is drawn in front of it, at every size and text scale.
void main() {
  Finder asset(String name) => find.byWidgetPredicate(
    (w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName == name,
  );

  // The middle of each paw's fingers in hold.webp (312 by 353 px), measured
  // from the picture's alpha, not from the widget.
  const pawL = Offset(11 / 312, 36 / 353), pawR = Offset(292 / 312, 34 / 353);

  for (final (width, textScale) in [(204.0, 1.0), (160.0, 1.0), (320.0, 2.0)]) {
    testWidgets(
      'the paws grip the bottom twig at $width wide, text x$textScale',
      (tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: MaterialApp(
              home: Scaffold(
                body: Center(child: WispBoard(width: width, still: true)),
              ),
            ),
          ),
        );

        final hold = tester.getRect(asset('assets/brand/wisp/hold.webp'));
        final twig = tester.getRect(asset('assets/brand/board/tw-b.webp').last);
        for (final p in [pawL, pawR]) {
          final paw = Offset(
            hold.left + p.dx * hold.width,
            hold.top + p.dy * hold.height,
          );
          expect(
            paw.dy,
            inInclusiveRange(twig.top, twig.bottom),
            reason: 'the twig must pass through the paw, not float above it',
          );
          expect(paw.dx, inInclusiveRange(twig.left, twig.right));
        }

        // Wisp is painted after the board, so the claws cover the twig.
        final order = tester
            .widgetList<Image>(find.byType(Image))
            .map((i) => (i.image as AssetImage).assetName)
            .toList();
        expect(
          order.indexOf('assets/brand/wisp/hold.webp'),
          greaterThan(order.lastIndexOf('assets/brand/board/tw-b.webp')),
        );
      },
    );
  }

  testWidgets('a short message sits in the middle of the slate', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: WispBoard(message: 'We did it\ntogether', still: true),
          ),
        ),
      ),
    );
    final top = tester.getRect(asset('assets/brand/board/tw-t.webp').last);
    final bottom = tester.getRect(asset('assets/brand/board/tw-b.webp').last);
    final chalk = tester.getRect(find.byType(RichText).first);
    final slateMiddle = (top.bottom + bottom.top) / 2;
    expect(chalk.center.dy, closeTo(slateMiddle, 3));
  });
}
