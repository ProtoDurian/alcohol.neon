// Wisp in Flutter moves exactly as in the web player that the animations are
// made with, and the Wisp widget plays, blends and respects Reduce Motion.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:alcohol_neon/features/dev/wisp_gallery_view.dart';
import 'package:alcohol_neon/theme/app_theme.dart';
import 'package:alcohol_neon/theme/colour_setting.dart';
import 'package:alcohol_neon/widgets/wisp.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puppet/puppet.dart';

void main() {
  // Real image decoding needs real time, so load before pumping.
  Future<void> preload(WidgetTester tester) =>
      tester.runAsync(() => Future.wait(WispPose.values.map(Wisp.preload)));

  Widget app(Widget child, {bool still = false}) => MaterialApp(
    theme: AppTheme.lightFor(AppColour.sky),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Center(child: child),
    ),
  );

  for (final pose in WispPose.values) {
    testWidgets('${pose.name} matches the web player', (tester) async {
      await preload(tester);
      final data = (await tester.runAsync(() => Wisp.preload(pose)))!;
      final puppet = Puppet(data);
      final cases =
          jsonDecode(
                File(
                  'test/fixtures/puppet/wisp-${pose.name}.expected.json',
                ).readAsStringSync(),
              )
              as List;
      var worst = 0.0;
      for (final c in cases) {
        puppet.update(
          puppet.sample(c['clip'] as String, (c['t'] as num).toDouble()),
        );
        expect(puppet.count, c['count'], reason: '${c['clip']} at ${c['t']}');
        for (final s in c['points'] as List) {
          final i = (s[0] as int) * 2;
          final got = [
            puppet.positions[i],
            puppet.positions[i + 1],
            puppet.uvs[i],
            puppet.uvs[i + 1],
          ];
          for (var k = 0; k < 4; k++) {
            final off = (got[k] - (s[k + 1] as num)).abs();
            if (off > worst) worst = off;
          }
        }
      }
      expect(worst, lessThan(.01), reason: 'pixels');
      expect(data.stage.width / data.stage.height, closeTo(pose.aspect, 1e-6));
    });
  }

  testWidgets('every clip exists, and every file clip has a name', (
    tester,
  ) async {
    await preload(tester);
    for (final pose in WispPose.values) {
      final data = (await tester.runAsync(() => Wisp.preload(pose)))!;
      expect(
        data.clips.keys.toSet(),
        WispClip.values.where((c) => c.pose == pose).map((c) => c.key).toSet(),
      );
    }
  });

  testWidgets('plays, loops, changes pose, holds still on Reduce Motion', (
    tester,
  ) async {
    await preload(tester);
    var loops = 0;
    Wisp wisp(WispClip clip) => Wisp(clip, width: 300, onLoop: () => loops++);
    await tester.pumpWidget(app(wisp(WispClip.cheer)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(loops, 0);
    await tester.pump(const Duration(milliseconds: 4100));
    expect(loops, 1);
    expect(find.bySemanticsLabel('Wisp the sloth'), findsOneWidget);

    await tester.pumpWidget(app(wisp(WispClip.swing)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PuppetView), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    expect(tester.getSize(find.byType(Wisp)).width, 300);

    await tester.pumpWidget(app(wisp(WispClip.swing), still: true));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swinging keeps the branch where the climb left it, and the '
      'climb carries on from there', (tester) async {
    await preload(tester);
    double along() =>
        (tester.state(find.byType(PuppetView)) as dynamic).current['along']
            as double;
    await tester.pumpWidget(app(const Wisp(WispClip.climb, width: 200)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    final climbed = along();
    expect(climbed, greaterThan(.2));

    await tester.pumpWidget(app(const Wisp(WispClip.swing, width: 200)));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(along(), closeTo(climbed, .01), reason: 'no slide back');
    }

    await tester.pumpWidget(app(const Wisp(WispClip.climb, width: 200)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(along(), closeTo(climbed, .01), reason: 'no jump');
    await tester.pump(const Duration(seconds: 3));
    expect(along(), greaterThan(climbed + .05), reason: 'climbs on');
  });

  testWidgets('the dev gallery plays a tapped clip', (tester) async {
    await preload(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightFor(AppColour.sky),
        home: const WispGalleryView(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text('sleepy'));
    await tester.pump();
    await tester.tap(find.text('sleepy'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<Wisp>(find.byType(Wisp)).clip, WispClip.sleepy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paints Wisp', (tester) async {
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder(), canvas = Canvas(rec);
      const clips = [
        (WispClip.wave, 2.0),
        (WispClip.crawl, 5.0),
        (WispClip.swing, 1.0),
      ];
      for (final (i, (clip, t)) in clips.indexed) {
        final puppet = Puppet(await Wisp.preload(clip.pose));
        puppet.update(puppet.sample(clip.key, t));
        canvas
          ..save()
          ..translate(i * 400.0, 0);
        puppet.paint(canvas, const Size(400, 400));
        canvas.restore();
      }
      final image = await rec.endRecording().toImage(1200, 400);
      final pixels = (await image.toByteData())!;
      for (var i = 0; i < clips.length; i++) {
        var painted = 0;
        for (var y = 0; y < 400; y++) {
          for (var x = i * 400; x < (i + 1) * 400; x++) {
            if (pixels.getUint8((y * 1200 + x) * 4 + 3) > 200) painted++;
          }
        }
        expect(painted, greaterThan(20000), reason: clips[i].$1.name);
      }
      final out = Platform.environment['WISP_PNG'];
      if (out != null) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  });
}
