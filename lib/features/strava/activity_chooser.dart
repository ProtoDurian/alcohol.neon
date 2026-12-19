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
/// [expand] fills the height it gets (the Edit sheet); otherwise the rows
/// scroll inside a 335 high box (New habit's step).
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
    if (widget.options.isEmpty) {
      return _Empty(
        'Couldn’t load activities.',
        action: widget.onRetry == null
            ? null
            : ChooserLink('Retry', onTap: widget.onRetry!),
      );
    }
    final q = _search.text;
    final rows = [
      for (final t in widget.options)
        if (_review ? widget.selected.contains(t) : activityMatches(t, q)) t,
    ];
    final Widget list = rows.isEmpty
        ? _Empty(
            _review ? 'Nothing selected.' : 'No activities match “$q”.',
            action: ChooserLink(
              _review ? 'All activities' : 'Clear search',
              onTap: _clearSearch,
            ),
          )
        : ListView.separated(
            controller: _scroll,
            shrinkWrap: !widget.expand,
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
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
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
          Expanded(child: list)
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

/// A 48 high search box with a magnifier and a clear button, as in the
/// Strava and charity lists.
class ChooserSearch extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  const ChooserSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    OutlineInputBorder edge(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 16),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: ink.muted, fontSize: 16),
        filled: true,
        fillColor: ink.solid,
        isDense: true,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
        prefixIcon: Icon(Icons.search_rounded, size: 20, color: ink.muted),
        prefixIconConstraints: const BoxConstraints(minWidth: 38),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
        border: edge(ink.line),
        enabledBorder: edge(ink.line),
        focusedBorder: edge(ink.accent, 2),
      ),
    );
  }
}

/// An underlined accent text link with a 48 tap height, such as "2 selected"
/// or "Clear all".
class ChooserLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const ChooserLink(this.label, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final accent = FlowInk.of(context).accent;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Align(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: accent,
                decoration: TextDecoration.underline,
                decorationColor: accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
