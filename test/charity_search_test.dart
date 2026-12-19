// The charity search New habit, Edit and Settings share: 51 asked, 50
// shown, sorted by name then ID, the saved charity first only when it's
// returned and nothing narrows the search, and older answers dropped.
import 'dart:async';
import 'dart:convert';

import 'package:alcohol_neon/data/charity_repository.dart';
import 'package:alcohol_neon/features/charity/charity_search.dart';
import 'package:alcohol_neon/networking/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// zinc's `/Charity` list, answered by [reply] for each request.
CharityRepository repo(
  Future<List<Map<String, Object?>>> Function(Uri) reply,
) => CharityRepository(
  ApiClient(
    baseUrl: Uri.parse('https://zinc.test'),
    tokenProvider: () async => null,
    client: MockClient(
      (r) async => http.Response(jsonEncode(await reply(r.url)), 200),
    ),
  ),
);

Map<String, Object?> charity(String id, String name) => {
  'id': id,
  'name': name,
};

void main() {
  test('asks for 51, shows 50, and sorts by name then ID', () async {
    Uri? asked;
    final s = CharitySearch(
      charities: repo((u) async {
        asked = u;
        return [
          for (var i = 50; i >= 0; i--) charity('c$i', 'Name'),
          charity('b', 'apple'),
        ];
      }),
    );
    await s.search();
    expect(asked!.queryParameters['Limit'], '51');
    expect(s.more, isTrue);
    expect(s.results, hasLength(50));
    // "apple" sorts before "Name" whatever the case; ties go by ID.
    expect(s.results!.take(3).map((c) => c.id), ['b', 'c0', 'c1']);
    s.dispose();
  });

  test('50 or fewer: no note', () async {
    final s = CharitySearch(charities: repo((_) async => [charity('a', 'A')]));
    await s.search();
    expect(s.more, isFalse);
    s.dispose();
  });

  test(
    'the saved charity goes first only when returned and unfiltered',
    () async {
      final s = CharitySearch(
        savedId: 's',
        charities: repo(
          (_) async => [charity('a', 'Apple'), charity('s', 'Zoo')],
        ),
      );
      await s.search();
      expect(s.results!.map((c) => c.id), ['s', 'a']);
      s.setCountry('SG');
      await s.search();
      expect(s.results!.map((c) => c.id), ['a', 's']);
      s.dispose();

      final missing = CharitySearch(
        savedId: 's',
        charities: repo((_) async => [charity('a', 'Apple')]),
      );
      await missing.search();
      expect(missing.results!.map((c) => c.id), ['a']);
      missing.dispose();
    },
  );

  test('keeps the last results while busy and drops an older answer', () async {
    final slow = Completer<List<Map<String, Object?>>>();
    final s = CharitySearch(
      charities: repo((u) {
        final name = u.queryParameters['Name'];
        if (name == 'old') return slow.future;
        return Future.value([charity(name ?? 'all', name ?? 'All')]);
      }),
    );
    await s.search();
    expect(s.results!.single.id, 'all');

    s.setName('old');
    final old = s.search();
    expect(s.busy, isTrue);
    expect(s.results!.single.id, 'all', reason: 'kept while busy');

    s.setName('new');
    await s.search();
    slow.complete([charity('old', 'Old')]);
    await old;
    expect(s.results!.single.id, 'new');
    expect(s.busy, isFalse);
    s.dispose();
  });

  test('names countries, and shows a new code as itself', () {
    expect(charityCountryNames, hasLength(60));
    expect(countryName('SG'), 'Singapore');
    expect(countryName('QQ'), 'QQ');
  });
}
