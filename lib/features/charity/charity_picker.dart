import 'package:flutter/material.dart';

import '../../data/cause_repository.dart';
import '../../data/charity_repository.dart';
import '../../generated/zinc/models/charity_principal_res.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_page.dart';
import 'charity_detail_view.dart';
import 'charity_finder.dart';
import 'charity_search.dart';

/// The charity page: the same [CharityFinder] and [CharitySearch] New habit
/// uses on its Charity step, on a page of its own.
///
/// Two modes:
///  - **selection**: tapping a result returns the [CharityPrincipalRes] via
///    `Navigator.pop`, and its info button opens the detail with "Choose this
///    charity". Used by the habit editor and Settings.
///  - **browse**: tapping a result opens [CharityDetailView].
class CharityBrowse extends StatefulWidget {
  final CharityRepository repository;

  /// Optional: when supplied, the Cause filter is populated from
  /// `GET /Causes`. Absent (null) omits the cause filter.
  final CauseRepository? causeRepository;

  /// When true, tapping a result returns it via `Navigator.pop`. When false,
  /// tapping opens the charity detail screen.
  final bool selectionMode;

  /// The charity already chosen, marked "Selected" in the results.
  final String? selectedId;

  const CharityBrowse({
    super.key,
    required this.repository,
    this.causeRepository,
    this.selectionMode = true,
    this.selectedId,
  });

  @override
  State<CharityBrowse> createState() => _CharityBrowseState();
}

/// The selection picker. Call sites (habit editor, Settings) push
/// `CharityPicker(repository: ...)` and get a [CharityPrincipalRes] back via
/// `Navigator.pop`.
class CharityPicker extends CharityBrowse {
  const CharityPicker({
    super.key,
    required super.repository,
    super.causeRepository,
    super.selectedId,
  }) : super(selectionMode: true);
}

class _CharityBrowseState extends State<CharityBrowse> {
  late final _search = CharitySearch(
    charities: widget.repository,
    causeRepository: widget.causeRepository,
    savedId: widget.selectedId,
  )..start();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _onTap(CharityPrincipalRes c) async {
    if (widget.selectionMode) {
      Navigator.pop(context, c);
      return;
    }
    await _openDetail(c);
  }

  /// Opens the detail. While picking, the detail offers "Choose this
  /// charity", which picks it here too.
  Future<void> _openDetail(CharityPrincipalRes c) async {
    final id = c.id;
    if (id == null) return;
    final chosen = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CharityDetailView(
          repository: widget.repository,
          charityId: id,
          choosable: widget.selectionMode,
        ),
      ),
    );
    if (chosen == true && mounted) Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return GlassPage(
      title: widget.selectionMode ? 'Find a charity' : 'Charities',
      children: [
        const SizedBox(height: 4),
        CharityFinder(
          search: _search,
          page: true,
          onPick: _onTap,
          note: (c) =>
              c.id != null && c.id == widget.selectedId ? 'Selected' : null,
          trailing: widget.selectionMode
              ? (c) => c.id == null
                    ? null
                    : IconButton(
                        tooltip: 'About ${c.name ?? 'this charity'}',
                        icon: Icon(Icons.info_outline_rounded, color: t.muted),
                        onPressed: () => _openDetail(c),
                      )
              : null,
        ),
      ],
    );
  }
}
