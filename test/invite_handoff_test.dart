import 'dart:io';

import 'package:alcohol_neon/features/nfc/invite_handoff.dart';
import 'package:flutter_test/flutter_test.dart';

/// InviteHandoff: the invite a friend tapped before installing, carried
/// through the install by Play's referrer or the iPhone clipboard.
void main() {
  const hosts = {'t.lazytax.club', 'argon.test'};
  final start = DateTime(2026, 12, 28, 9);
  late Directory dir;
  late DateTime now;
  late int asks;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('handoff');
    now = start;
    asks = 0;
  });
  tearDown(() => dir.delete(recursive: true));

  InviteHandoff handoff(Map<String, Object?>? found) => InviteHandoff(
    directory: () async => dir,
    find: () async {
      asks++;
      return found;
    },
    now: () => now,
  );

  test('keeps the invite through relaunches until it opens', () async {
    final link = {'link': 'https://argon.test/c/Quest1234'};
    expect(await handoff(link).pending(hosts), Uri.parse(link['link']!));
    // A relaunch (say, during sign-up) still has it, without asking again.
    expect(await handoff(link).pending(hosts), Uri.parse(link['link']!));
    expect(asks, 1);

    await handoff(link).clear();
    expect(await handoff(link).pending(hosts), isNull);
    expect(asks, 1, reason: 'the phone is only ever asked on the first launch');
  });

  test('quests off on the first launch: turning them on later never reads '
      'the phone', () async {
    final link = {'link': 'https://argon.test/f/Friend12'};
    expect(await handoff(link).pendingIf(false, hosts), isNull);
    // A later start, after zinc turned quests on: the clipboard now holds
    // the user's own invite, copied to share. It must not open.
    expect(await handoff(link).pendingIf(true, hosts), isNull);
    expect(asks, 0);
  });

  test(
    'zinc not reached on the first launch: a later start still asks',
    () async {
      final link = {'link': 'https://argon.test/c/Quest1234'};
      expect(await handoff(link).pendingIf(null, hosts), isNull);
      expect(asks, 0);
      expect(
        await handoff(link).pendingIf(true, hosts),
        Uri.parse(link['link']!),
      );
      expect(asks, 1);
    },
  );

  test('ignores a clipboard or referrer that is not an invite', () async {
    for (final raw in [
      'https://example.com/c/Quest1234', // another site
      'https://argon.test/pricing', // our site, not an invite
      'utm_source=google-play&utm_medium=organic', // Play's default referrer
      'hello',
    ]) {
      final d = await Directory.systemTemp.createTemp('handoff');
      final h = InviteHandoff(
        directory: () async => d,
        find: () async => {'link': raw},
        now: () => now,
      );
      expect(await h.pending(hosts), isNull, reason: raw);
      await d.delete(recursive: true);
    }
  });

  test('reads a friend invite, and a percent-encoded referrer', () async {
    expect(
      await handoff({
        'link': 'https%3A%2F%2Fargon.test%2Ff%2Fab23cdefgh',
      }).pending(hosts),
      Uri.parse('https://argon.test/f/ab23cdefgh'),
    );
  });

  test('expires 7 days after the tap, like the link', () async {
    // Android: Play's click time, 6 days before the first launch.
    final clicked = start.subtract(const Duration(days: 6));
    final h = handoff({
      'link': 'https://argon.test/c/Quest1234',
      'clickedAt': clicked.millisecondsSinceEpoch ~/ 1000,
    });
    expect(await h.pending(hosts), isNotNull);
    now = start.add(const Duration(days: 1, minutes: 1));
    expect(await h.pending(hosts), isNull);
  });

  test('a phone without the channel just has no invite', () async {
    final h = InviteHandoff(
      directory: () async => dir,
      find: () async => throw Exception('no plugin'),
    );
    expect(await h.pending(hosts), isNull);
  });
}
