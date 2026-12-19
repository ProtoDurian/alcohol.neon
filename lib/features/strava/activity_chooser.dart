import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/glass.dart';
import '../habit/flow_widgets.dart';
import 'strava_activities.dart';

/// The Strava activities list: search, the selected count, and a row per
/// activity with its picture, name and checkbox. The search runs on the
/// device and never clears picks it hides. Tapping the count shows only the
/// picks; tapping it again shows all. [action] sits opposite the count,
/// such as New habit's Done. With no [options] it offers [onRetry].
///
/// With [expand] the rows take what height is left, up to their own (the
/// Edit sheet); otherwise they scroll inside a 335 high box (New habit's
/// step).
class ActivityChooser extends StatefulWidget {
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final VoidCallback? onRetry;
  final Widget? action;
  final bool expand;
  const ActivityChooser({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.onRetry,
    this.action,
    this.expand = false,
  });

  @override
  State<ActivityChooser> createState() => _ActivityChooserState();
}

class _ActivityChooserState extends State<ActivityChooser> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  bool _review = false;

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toggle(String type) {
    HapticFeedback.selectionClick();
    final next = {...widget.selected};
    next.contains(type) ? next.remove(type) : next.add(type);
    widget.onChanged(next);
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _review = false);
  }

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final q = _search.text;
    final rows = [
      for (final t in widget.options)
        if (_review ? widget.selected.contains(t) : activityMatches(t, q)) t,
    ];
    final Widget list = widget.options.isEmpty
        // The picks stay; only the list failed.
        ? _Empty(
            'Couldn’t load activities.',
            action: widget.onRetry == null
                ? null
                : ChooserLink('Retry', onTap: widget.onRetry!),
          )
        : rows.isEmpty
        ? _Empty(
            _review ? 'Nothing selected.' : 'No activities match “$q”.',
            action: ChooserLink(
              _review ? 'All activities' : 'Clear search',
              onTap: _clearSearch,
            ),
          )
        : ListView.separated(
            controller: _scroll,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: rows.length,
            separatorBuilder: (_, _) => Divider(height: 1, color: ink.line),
            itemBuilder: (_, i) => _Row(
              rows[i],
              on: widget.selected.contains(rows[i]),
              onTap: () => _toggle(rows[i]),
            ),
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChooserSearch(
          controller: _search,
          hint: 'Search activities',
          onChanged: (_) => setState(() {
            _review = false;
            if (_scroll.hasClients) _scroll.jumpTo(0);
          }),
        ),
        Row(
          children: [
            ChooserLink(
              _review ? 'All activities' : '${widget.selected.length} selected',
              onTap: () => setState(() => _review = !_review),
            ),
            const Spacer(),
            ?widget.action,
          ],
        ),
        if (widget.expand)
          Flexible(child: list)
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 335),
            child: list,
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  final String type;
  final bool on;
  final VoidCallback onTap;
  const _Row(this.type, {required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Semantics(
      checked: on,
      button: true,
      label: activityLabel(type),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                ActivityArt(type),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    activityLabel(type),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedContainer(
                  duration: GlassMotion.of(context, GlassMotion.fast),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: on ? ink.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: on ? ink.accent : ink.muted,
                      width: 1.5,
                    ),
                  ),
                  child: on
                      ? Icon(Icons.check_rounded, size: 16, color: ink.onAccent)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String text;
  final Widget? action;
  const _Empty(this.text, {this.action});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center),
        ?action,
      ],
    ),
  );
}
