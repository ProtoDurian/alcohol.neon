import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/problem.dart';
import '../../data/cause_repository.dart';
import '../../data/charity_repository.dart';
import '../../generated/zinc/models/cause_principal_res.dart';
import '../../generated/zinc/models/charity_principal_res.dart';

/// Names for the countries zinc filters charities by. A code missing here
/// shows as the code itself.
const charityCountryNames = {
  'AE': 'United Arab Emirates',
  'AR': 'Argentina',
  'AT': 'Austria',
  'AU': 'Australia',
  'BE': 'Belgium',
  'BG': 'Bulgaria',
  'BR': 'Brazil',
  'CA': 'Canada',
  'CH': 'Switzerland',
  'CL': 'Chile',
  'CN': 'China',
  'CO': 'Colombia',
  'CZ': 'Czechia',
  'DE': 'Germany',
  'DK': 'Denmark',
  'EE': 'Estonia',
  'EG': 'Egypt',
  'ES': 'Spain',
  'FI': 'Finland',
  'FR': 'France',
  'GB': 'United Kingdom',
  'GR': 'Greece',
  'HK': 'Hong Kong',
  'HR': 'Croatia',
  'HU': 'Hungary',
  'ID': 'Indonesia',
  'IE': 'Ireland',
  'IL': 'Israel',
  'IN': 'India',
  'IS': 'Iceland',
  'IT': 'Italy',
  'JP': 'Japan',
  'KE': 'Kenya',
  'KR': 'South Korea',
  'LT': 'Lithuania',
  'LU': 'Luxembourg',
  'LV': 'Latvia',
  'MX': 'Mexico',
  'MY': 'Malaysia',
  'NG': 'Nigeria',
  'NL': 'Netherlands',
  'NO': 'Norway',
  'NZ': 'New Zealand',
  'PE': 'Peru',
  'PH': 'Philippines',
  'PL': 'Poland',
  'PT': 'Portugal',
  'RO': 'Romania',
  'RU': 'Russia',
  'SA': 'Saudi Arabia',
  'SE': 'Sweden',
  'SG': 'Singapore',
  'SI': 'Slovenia',
  'SK': 'Slovakia',
  'TH': 'Thailand',
  'TR': 'Türkiye',
  'UA': 'Ukraine',
  'US': 'United States',
  'VN': 'Vietnam',
  'ZA': 'South Africa',
};

/// A country's name, or its code when the app doesn't know it.
String countryName(String code) => charityCountryNames[code] ?? code;

/// A cause from zinc: its key and its name split into the last part
/// ([label]) and the parts before it ([parent]): "Society > Clean Water" is
/// Clean Water under Society.
class CharityCause {
  final String key;
  final String label;
  final String? parent;
  const CharityCause(this.key, this.label, this.parent);

  factory CharityCause.from(CausePrincipalRes c) {
    final parts = (c.name ?? c.key ?? '')
        .split('>')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return CharityCause(
      c.key ?? '',
      parts.isEmpty ? c.key ?? '' : parts.last,
      parts.length < 2 ? null : parts.sublist(0, parts.length - 1).join(' › '),
    );
  }
}

/// The charity search New habit, Edit and Settings share: a name (searched
/// 0.3 seconds after typing stops), a country and a cause (searched at
/// once). It asks zinc for 51 and shows 50, so [more] says whether there
/// are others. Results are sorted by name, then ID, and the saved charity
/// moves to the top when it's returned and nothing narrows the search. While
/// a search runs, [results] keeps the last answer and [busy] is true; an
/// answer to an older search is dropped.
class CharitySearch extends ChangeNotifier {
  CharitySearch({
    required this.charities,
    this.causeRepository,
    this.savedId,
    this.debounce = const Duration(milliseconds: 300),
  });

  final CharityRepository charities;
  final CauseRepository? causeRepository;
  final String? savedId;
  final Duration debounce;

  static const shown = 50;

  String _name = '';
  String _country = '';
  String _cause = '';
  String get name => _name;
  String get country => _country;
  String get cause => _cause;

  List<CharityPrincipalRes>? _results;
  bool _more = false;
  bool _busy = false;
  Problem? _error;

  /// The last answer, at most 50; null before the first.
  List<CharityPrincipalRes>? get results => _results;
  bool get more => _more;
  bool get busy => _busy;
  Problem? get error => _error;

  List<String>? _countries;
  List<CharityCause>? _causes;
  Problem? _countriesError;
  Problem? _causesError;

  /// The filter options by name; null while loading.
  List<String>? get countries => _countries;
  List<CharityCause>? get causes => _causes;
  bool get countriesFailed => _countriesError != null;
  bool get causesFailed => _causesError != null;

  /// Why the filter options didn't load.
  Problem? get countriesError => _countriesError;
  Problem? get causesError => _causesError;

  bool get filtered =>
      _name.trim().isNotEmpty || _country.isNotEmpty || _cause.isNotEmpty;

  Timer? _timer;
  int _gen = 0;
  bool _disposed = false;

  /// Loads the filter options and runs the first search.
  void start() {
    loadCountries();
    if (causeRepository != null) loadCauses();
    search();
  }

  void setName(String value) {
    _name = value;
    _timer?.cancel();
    _timer = Timer(debounce, search);
  }

  void setCountry(String code) {
    _country = code;
    search();
  }

  void setCause(String key) {
    _cause = key;
    search();
  }

  /// Resets the name and both filters.
  void clearAll() {
    _name = '';
    _country = '';
    _cause = '';
    search();
  }

  Future<void> search() async {
    _timer?.cancel();
    final gen = ++_gen;
    _busy = true;
    _error = null;
    _notify();
    final res = await charities.list(
      name: _name.trim().isEmpty ? null : _name.trim(),
      country: _country.isEmpty ? null : _country,
      causeKey: _cause.isEmpty ? null : _cause,
      limit: shown + 1,
      skip: 0,
    );
    if (_disposed || gen != _gen) return;
    _busy = false;
    switch (res) {
      case Ok(:final value):
        final sorted = [...value]..sort(_byName);
        _more = sorted.length > shown;
        final page = sorted.take(shown).toList();
        final saved = page.indexWhere((c) => c.id == savedId);
        if (saved > 0 && !filtered) page.insert(0, page.removeAt(saved));
        _results = page;
      case Err(:final problem):
        _error = problem;
    }
    _notify();
  }

  static int _byName(CharityPrincipalRes a, CharityPrincipalRes b) {
    final byName = (a.name ?? '').toLowerCase().compareTo(
      (b.name ?? '').toLowerCase(),
    );
    return byName != 0 ? byName : (a.id ?? '').compareTo(b.id ?? '');
  }

  Future<void> loadCountries() async {
    _countriesError = null;
    _countries = null;
    _notify();
    final res = await charities.supportedCountries();
    if (_disposed) return;
    switch (res) {
      case Ok(:final value):
        _countries = [...value]
          ..sort((a, b) => countryName(a).compareTo(countryName(b)));
      case Err(:final problem):
        _countriesError = problem;
    }
    _notify();
  }

  /// zinc returns at most 100 causes a page, so this reads pages until one
  /// comes back short.
  Future<void> loadCauses() async {
    final repo = causeRepository;
    if (repo == null) return;
    _causesError = null;
    _causes = null;
    _notify();
    const page = 100;
    final all = <CausePrincipalRes>[];
    while (true) {
      final res = await repo.list(limit: page, skip: all.length);
      if (_disposed) return;
      switch (res) {
        case Ok(:final value):
          all.addAll(value);
          if (value.length == page) continue;
        case Err(:final problem):
          _causesError = problem;
          _notify();
          return;
      }
      break;
    }
    _causes = [
      for (final c in all)
        if ((c.key ?? '').isNotEmpty) CharityCause.from(c),
    ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
