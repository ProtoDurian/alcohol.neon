import 'package:flutter/material.dart';

import '../../generated/zinc/models/charity_principal_res.dart';
import '../../theme/glass.dart';
import '../../widgets/error_card.dart';
import '../habit/flow_widgets.dart';
import 'charity_search.dart';

/// Find a charity: the name search, Country and Cause filters that open in
/// place with their own search, Clear all, and up to 50 results. New habit
/// shows it on the Charity step with the results scrolling in a 335 high
/// box; the separate charity page sets [page] and lets the page scroll them.
class CharityFinder extends StatefulWidget {
  final CharitySearch search;
  final ValueChanged<CharityPrincipalRes> onPick;
  final bool page;

  /// Replaces a result's chevron, such as the page's info button.
  final Widget? Function(CharityPrincipalRes)? trailing;

  /// A note under a result's countries, such as "Selected".
  final String? Function(CharityPrincipalRes)? note;

  const CharityFinder({
    super.key,
    required this.search,
    required this.onPick,
    this.page = false,
    this.trailing,
    this.note,
  });

  @override
  State<CharityFinder> createState() => _CharityFinderState();
}

enum _Filter { none, country, cause }

class _CharityFinderState extends State<CharityFinder> {
  late final _name = TextEditingController(text: widget.search.name);
  final _filterQuery = TextEditingController();
  _Filter _open = _Filter.none;

  CharitySearch get _s => widget.search;

  @override
  void initState() {
    super.initState();
    _s.addListener(_changed);
  }

  @override
  void dispose() {
    _s.removeListener(_changed);
    _name.dispose();
    _filterQuery.dispose();
    super.dispose();
  }

  void _changed() {
    if (_name.text != _s.name) _name.text = _s.name;
    setState(() {});
  }

  void _toggle(_Filter f) {
    _filterQuery.clear();
    setState(() => _open = _open == f ? _Filter.none : f);
  }

  void _pickFilter(String value) {
    final f = _open;
    setState(() => _open = _Filter.none);
    f == _Filter.country ? _s.setCountry(value) : _s.setCause(value);
  }

  @override
  Widget build(BuildContext context) {
    final cause = _s.causes?.where((c) => c.key == _s.cause).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ChooserSearch(
          controller: _name,
          hint: 'Search charities',
          onChanged: _s.setName,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _FilterChip(
              'Country: ${_s.country.isEmpty ? 'Any' : countryName(_s.country)}',
              open: _open == _Filter.country,
              on: _s.country.isNotEmpty,
              onTap: () => _toggle(_Filter.country),
            ),
            if (_s.causeRepository != null)
              _FilterChip(
                'Cause: ${_s.cause.isEmpty ? 'Any' : cause?.label ?? _s.cause}',
                open: _open == _Filter.cause,
                on: _s.cause.isNotEmpty,
                onTap: () => _toggle(_Filter.cause),
              ),
          ],
        ),
        if (_open != _Filter.none) _filterBox(),
        const SizedBox(height: 4),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Results',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            ChooserLink(
              'Clear all',
              onTap: () {
                setState(() => _open = _Filter.none);
                _s.clearAll();
              },
            ),
          ],
        ),
        ..._results(),
      ],
    );
  }

  Widget _filterBox() {
    final ink = FlowInk.of(context);
    final country = _open == _Filter.country;
    final failed = country ? _s.countriesFailed : _s.causesFailed;
    final q = _filterQuery.text.trim().toLowerCase();
    final current = country ? _s.country : _s.cause;
    final options = <(String, String, String?)>[
      ('', 'Any', null),
      if (country)
        for (final code in _s.countries ?? const <String>[])
          (code, countryName(code), null)
      else
        for (final c in _s.causes ?? const <CharityCause>[])
          (c.key, c.label, c.parent),
    ];
    final shown = [
      for (final o in options)
        if (o.$1.isEmpty || '${o.$3 ?? ''} ${o.$2}'.toLowerCase().contains(q))
          o,
    ];
    final loading = country ? _s.countries == null : _s.causes == null;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ink.glass,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GlassTokens.of(context).edge, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChooserSearch(
            controller: _filterQuery,
            hint: country ? 'Search countries' : 'Search causes',
            onChanged: (_) => setState(() {}),
          ),
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ErrorCard(
                problem: (country ? _s.countriesError : _s.causesError)!,
                screen: 'charity_finder',
                doing: country ? 'load countries' : 'load causes',
                onRetry: country ? _s.loadCountries : _s.loadCauses,
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 238),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: shown.length + (loading ? 1 : 0),
                separatorBuilder: (_, _) =>
                    Divider(height: 0.5, thickness: 0.5, color: ink.line),
                itemBuilder: (_, i) {
                  if (i == shown.length) return const _Spinner();
                  final (value, label, parent) = shown[i];
                  return _Item(
                    title: label,
                    subtitle: parent,
                    size: 14,
                    selected: value == current,
                    onTap: () => _pickFilter(value),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _results() {
    final ink = FlowInk.of(context);
    if (_s.error case final error? when !_s.busy) {
      return [
        ErrorCard(
          problem: error,
          screen: 'charity_finder',
          doing: 'load charities',
          thing: 'charity',
          onRetry: _s.search,
        ),
      ];
    }
    final items = _s.results;
    final searching = Row(
      children: [
        SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: ink.accent,
            backgroundColor: ink.line,
          ),
        ),
        const SizedBox(width: 10),
        Text('Searching…', style: TextStyle(fontSize: 13, color: ink.muted)),
      ],
    );
    if (items == null) {
      return [Padding(padding: const EdgeInsets.all(6), child: searching)];
    }
    final Widget body;
    if (items.isEmpty) {
      body = const _Message(
        'No charities found.',
        detail: 'Try another name or clear filters.',
      );
    } else {
      final rows = [
        for (final c in items)
          _Item(
            title: c.name ?? 'Unnamed charity',
            subtitle: [
              ?widget.note?.call(c),
              (c.countries ?? const []).map(countryName).join(', '),
            ].where((s) => s.isNotEmpty).join(' · '),
            twoLines: true,
            trailing: widget.trailing?.call(c),
            onTap: c.id == null ? null : () => widget.onPick(c),
          ),
      ];
      body = Container(
        decoration: BoxDecoration(
          color: ink.glass,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: GlassTokens.of(context).edge, width: 0.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: widget.page
            ? Column(children: _divided(rows, ink.line))
            : ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 335),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: _divided(rows, ink.line),
                ),
              ),
      );
    }
    return [
      if (_s.busy)
        Padding(padding: const EdgeInsets.only(bottom: 6), child: searching),
      // The last answer stays, dimmed and locked, until the new one comes.
      IgnorePointer(
        ignoring: _s.busy,
        child: AnimatedOpacity(
          opacity: _s.busy ? 0.45 : 1,
          duration: GlassMotion.of(context, GlassMotion.fast),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_s.more && items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Showing 50. Add a name or filter.',
                    style: TextStyle(fontSize: 13, color: ink.muted),
                  ),
                ),
              body,
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _divided(List<Widget> rows, Color line) => [
    for (var i = 0; i < rows.length; i++) ...[
      if (i > 0) Divider(height: 0.5, thickness: 0.5, color: line),
      rows[i],
    ],
  ];
}

/// Country or Cause: at least 48 high, wraps under large text, outlined in
/// the accent while open or set.
class _FilterChip extends StatelessWidget {
  final String label;
  final bool open;
  final bool on;
  final VoidCallback onTap;
  const _FilterChip(
    this.label, {
    required this.open,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final active = open || on;
    final fg = active ? ink.accent : Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      expanded: open,
      child: Pressable(
        onTap: onTap,
        scale: 0.96,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: ink.solid,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active ? ink.accent : GlassTokens.of(context).edge,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                open
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: fg,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A list row: a title (up to 2 lines with [twoLines]), a small line under
/// it, and a tick when [selected] or a chevron when it opens something.
class _Item extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool twoLines;
  final bool selected;
  final double size;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _Item({
    required this.title,
    this.subtitle,
    this.twoLines = false,
    this.selected = false,
    this.size = 16,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final sub = subtitle ?? '';
    return Semantics(
      button: true,
      selected: selected,
      // The full name, even when the row cuts it short.
      label: sub.isEmpty ? title : '$title, $sub',
      excludeSemantics: trailing == null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: twoLines ? 2 : null,
                        overflow: twoLines ? TextOverflow.ellipsis : null,
                        style: TextStyle(
                          fontSize: size,
                          height: twoLines ? 21 / 16 : null,
                          fontWeight: twoLines
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          sub,
                          style: TextStyle(
                            fontSize: 13,
                            height: 18 / 13,
                            color: ink.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (trailing case final trailing?)
                  trailing
                else if (selected)
                  Icon(Icons.check_rounded, size: 20, color: ink.muted)
                else if (twoLines)
                  Icon(Icons.chevron_right_rounded, size: 18, color: ink.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  final String? detail;
  const _Message(this.text, {this.detail});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
    child: Column(
      children: [
        Text(text, textAlign: TextAlign.center),
        if (detail case final detail?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: FlowInk.of(context).muted),
            ),
          ),
      ],
    ),
  );
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Center(
      child: SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: FlowInk.of(context).muted,
        ),
      ),
    ),
  );
}
