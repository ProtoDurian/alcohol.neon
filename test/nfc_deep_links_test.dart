import 'dart:async';

import 'package:alcohol_neon/config/quests_feature.dart';
import 'package:alcohol_neon/features/nfc/habit_schedule.dart';
import 'package:alcohol_neon/features/nfc/nfc_deep_links.dart';
import 'package:flutter_test/flutter_test.dart';

/// NfcDeepLinkService parking/consume semantics (via an injected link stream —
/// no platform channels) and the pure tap-day schedule check.
void main() {
  final base = Uri.parse('https://t.lazytax.club/t/');
  const tagId = '3f9c2b7e-1a2b-4c3d-8e9f-0a1b2c3d4e5f';

  group('NfcDeepLinkService', () {
    test('parks the tag id from a /t/{id} link and notifies', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);
      var notified = 0;
      svc.addListener(() => notified++);

      svc.start(base);
      links.add(Uri.parse('https://t.lazytax.club/t/$tagId'));
      await Future<void>.delayed(Duration.zero);

      expect(svc.pendingTagId, tagId);
      expect(notified, 1);

      expect(svc.consume(), tagId);
      expect(svc.pendingTagId, isNull, reason: 'consume clears the parked id');
      expect(svc.consume(), isNull, reason: 'second consume yields nothing');

      await links.close();
    });

    test('ignores non-tag links (other paths / hosts / bad ids)', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);
      var notified = 0;
      svc.addListener(() => notified++);

      svc.start(base);
      links.add(Uri.parse('https://t.lazytax.club/billing'));
      links.add(Uri.parse('https://evil.example/t/$tagId'));
      links.add(
        Uri.parse('https://lazytax.club/t/$tagId'),
      ); // pre-release domain
      links.add(Uri.parse('https://t.lazytax.club/t/x')); // too short
      await Future<void>.delayed(Duration.zero);

      expect(svc.pendingTagId, isNull);
      expect(notified, 0);

      await links.close();
    });

    test('parks a /f/{code} invite on the tag host, not as a tag', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);

      svc.start(base);
      links.add(Uri.parse('https://lazytax.club/f/ab23cdefgh')); // other host
      links.add(Uri.parse('https://t.lazytax.club/x/ab23cdefgh'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.pendingInviteCode, isNull);

      links.add(Uri.parse('https://t.lazytax.club/f/AB23cdefgh/'));
      await Future<void>.delayed(Duration.zero);

      expect(svc.pendingTagId, isNull);
      expect(svc.consumeInvite(), 'ab23cdefgh');
      expect(svc.pendingInviteCode, isNull);

      await links.close();
    });

    test('a /c/{code} quest invite parks for Join, keeping its case', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);

      svc.start(base);
      links.add(Uri.parse('https://lazytax.club/c/k7Pq2XwT9a')); // other host
      await Future<void>.delayed(Duration.zero);
      expect(svc.hasQuest, isFalse);

      links.add(Uri.parse('https://t.lazytax.club/c/k7Pq2XwT9a'));
      await Future<void>.delayed(Duration.zero);

      expect(svc.pendingInviteCode, isNull, reason: 'not a friend invite');
      expect(svc.consumeQuest(), (code: 'k7Pq2XwT9a', id: null));
      expect(svc.hasQuest, isFalse);

      // The web page's "I have the app" opens the app scheme with the code.
      links.add(Uri.parse('https://t.lazytax.club/quest?code=k7Pq2XwT9a'));
      links.add(
        Uri.parse('cloud.durian.pichu.alcohol.neon.app://quest?code=x'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(svc.hasQuest, isFalse, reason: 'web host or a bad code');
      links.add(
        Uri.parse(
          'cloud.durian.pichu.alcohol.neon.app://quest?code=k7Pq2XwT9a',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(svc.consumeQuest(), (code: 'k7Pq2XwT9a', id: null));

      await links.close();
    });

    test(
      'with quests off, quest links are ignored but tags still work',
      () async {
        final links = StreamController<Uri>();
        final svc = NfcDeepLinkService(links: () => links.stream);

        svc.start(base, quests: QuestsFeature()..answer(false));
        links.add(Uri.parse('https://t.lazytax.club/c/k7Pq2XwT9a'));
        links.add(
          Uri.parse('cloud.durian.raichu.alcohol.neon.app://quest?id=q1'),
        );
        links.add(Uri.parse('https://t.lazytax.club/t/$tagId'));
        await Future<void>.delayed(Duration.zero);

        expect(svc.hasQuest, isFalse);
        expect(svc.pendingTagId, tagId);

        await links.close();
      },
    );

    test(
      'a quest link from a cold start waits for the switch, then opens',
      () async {
        final links = StreamController<Uri>();
        final svc = NfcDeepLinkService(links: () => links.stream);
        final quests = QuestsFeature();
        var notified = 0;
        svc.addListener(() => notified++);

        svc.start(base, quests: quests);
        links.add(Uri.parse('https://t.lazytax.club/c/k7Pq2XwT9a'));
        await Future<void>.delayed(Duration.zero);
        expect(svc.hasQuest, isFalse, reason: 'not known yet: nothing opens');
        expect(svc.consumeQuest(), (code: null, id: null));

        notified = 0;
        quests.answer(true);
        expect(notified, 1, reason: 'the listener re-checks once it is known');
        expect(svc.hasQuest, isTrue);
        expect(svc.consumeQuest(), (code: 'k7Pq2XwT9a', id: null));

        await links.close();
      },
    );

    test('a waiting quest link is dropped when zinc says off', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);
      final quests = QuestsFeature();

      svc.start(base, quests: quests);
      links.add(
        Uri.parse('cloud.durian.raichu.alcohol.neon.app://quest?id=q1'),
      );
      await Future<void>.delayed(Duration.zero);
      quests.answer(false);
      expect(svc.hasQuest, isFalse);
      quests.answer(true);
      expect(svc.hasQuest, isFalse, reason: 'dropped, not kept for later');

      await links.close();
    });

    test('a parked quest link does not open once quests turn off', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);
      final quests = QuestsFeature()..answer(true);

      svc.start(base, quests: quests);
      links.add(Uri.parse('https://t.lazytax.club/c/k7Pq2XwT9a'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.hasQuest, isTrue);
      quests.answer(false);
      expect(svc.hasQuest, isFalse);
      expect(svc.consumeQuest(), (code: null, id: null));

      await links.close();
    });

    test('a quest widget tap parks its quest id', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);

      svc.start(base);
      // A web link with the same shape is not the widget.
      links.add(Uri.parse('https://t.lazytax.club/quest?id=q1'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.hasQuest, isFalse);

      links.add(Uri.parse('cloud.atomi.pichu.alcohol.neon.app://quest?id=q1'));
      await Future<void>.delayed(Duration.zero);

      expect(svc.consumeQuest(), (code: null, id: 'q1'));

      await links.close();
    });

    test('invite links on the landscape invite host open the app', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);

      svc.start(base, inviteBase: Uri.parse('https://argon.test/'));
      // Tags stay on the tag host only.
      links.add(Uri.parse('https://argon.test/t/$tagId'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.pendingTagId, isNull);

      links.add(Uri.parse('https://argon.test/c/Quest1234'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.consumeQuest(), (code: 'Quest1234', id: null));

      links.add(Uri.parse('https://argon.test/f/ab23cdefgh'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.consumeInvite(), 'ab23cdefgh');

      // Links already shared on the tag host still work.
      links.add(Uri.parse('https://t.lazytax.club/f/zz23cdefgh'));
      await Future<void>.delayed(Duration.zero);
      expect(svc.consumeInvite(), 'zz23cdefgh');

      await links.close();
    });

    test('a newer link replaces an unconsumed one', () async {
      final links = StreamController<Uri>();
      final svc = NfcDeepLinkService(links: () => links.stream);

      svc.start(base);
      links.add(Uri.parse('https://t.lazytax.club/t/$tagId'));
      links.add(Uri.parse('https://t.lazytax.club/t/aaaabbbb-cccc-dddd'));
      await Future<void>.delayed(Duration.zero);

      expect(svc.pendingTagId, 'aaaabbbb-cccc-dddd');

      await links.close();
    });
  });

  group('scheduledOnDate', () {
    test('matches zinc PascalCase day names against the dd-MM-yyyy date', () {
      // 11-07-2026 is a Saturday (zinc StandardDateFormat, NOT ISO).
      expect(scheduledOnDate(['Saturday'], '11-07-2026'), isTrue);
      expect(scheduledOnDate(['Monday', 'Friday'], '11-07-2026'), isFalse);
      expect(
        scheduledOnDate([
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ], '11-07-2026'),
        isTrue,
      );
      // The exact shape from the field bug: Sunday 09-08-2026, weekend habit.
      expect(scheduledOnDate(['Saturday', 'Sunday'], '09-08-2026'), isTrue);
    });

    test('empty schedule or malformed date → not scheduled', () {
      expect(scheduledOnDate(const [], '11-07-2026'), isFalse);
      expect(scheduledOnDate(['Saturday'], 'not-a-date'), isFalse);
      expect(
        scheduledOnDate(['Saturday'], '2026-07-11'),
        isFalse,
        reason:
            'ISO order is NOT the zinc contract — regression guard for '
            'the dd-MM-yyyy mixup that broke tap-to-complete',
      );
    });
  });
}
