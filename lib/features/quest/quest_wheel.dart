import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'quest_style.dart';

/// The mockup's `.wh`: spinning columns side by side over one band, 236
/// tall. The middle row is the pick; the rows above and below fade.
class QuestWheel extends StatelessWidget {
  final List<Widget> columns;
  const QuestWheel({super.key, required this.columns});

  static const height = 236.0, row = 47.2;

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: (height - 52) / 2,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: k.dash.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < columns.length; i++) ...[
                  if (i > 0) const SizedBox(width: 26),
                  columns[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One spinning column of [items]; [label] reads each for screen readers.
class WheelColumn<T> extends StatefulWidget {
  final List<T> items;
  final T value;
  final String Function(T) text;
  final ValueChanged<T> onChanged;
  final String label;
  const WheelColumn({
    super.key,
    required this.items,
    required this.value,
    required this.text,
    required this.onChanged,
    required this.label,
  });

  @override
  State<WheelColumn<T>> createState() => _WheelColumnState<T>();
}

class _WheelColumnState<T> extends State<WheelColumn<T>> {
  late int at = _index(widget.value);
  late final FixedExtentScrollController _scroll = FixedExtentScrollController(
    initialItem: at,
  );

  int _index(T v) => widget.items.indexOf(v).clamp(0, widget.items.length - 1);

  @override
  void didUpdateWidget(WheelColumn<T> old) {
    super.didUpdateWidget(old);
    final i = _index(widget.value);
    if (i != at) {
      at = i;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpToItem(i);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(int by) {
    final i = (at + by).clamp(0, widget.items.length - 1);
    _scroll.animateToItem(
      i,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      label: widget.label,
      value: widget.text(widget.items[at]),
      increasedValue: at + 1 < widget.items.length
          ? widget.text(widget.items[at + 1])
          : null,
      decreasedValue: at > 0 ? widget.text(widget.items[at - 1]) : null,
      onIncrease: () => _move(1),
      onDecrease: () => _move(-1),
      child: ExcludeSemantics(
        child: SizedBox(
          width: _width(context),
          child: ListWheelScrollView.useDelegate(
              controller: _scroll,
              itemExtent: QuestWheel.row,
              diameterRatio: 1000,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) {
                HapticFeedback.selectionClick();
                setState(() => at = i);
                widget.onChanged(widget.items[i]);
              },
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: widget.items.length,
                builder: (context, i) => WheelText(
                  widget.text(widget.items[i]),
                  far: (i - at).abs(),
                  color: k.ink,
                ),
              ),
          ),
        ),
      ),
    );
  }

  /// As wide as its longest word picked, at least 64 (`.wc`).
  double _width(BuildContext context) {
    var w = 64.0;
    for (final x in widget.items) {
      final p = TextPainter(
        text: TextSpan(
          text: widget.text(x),
          style: DefaultTextStyle.of(
            context,
          ).style.merge(const TextStyle(fontSize: 29, fontWeight: FontWeight.w600)),
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      if (p.width > w) w = p.width;
    }
    return w + 2;
  }
}

/// A column that doesn't spin, such as "a day" beside the unit.
class WheelFixed extends StatelessWidget {
  final String text;
  const WheelFixed(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: WheelText(text, far: 0, color: QuestInk.of(context).ink),
  );
}

/// The mockup's `.wc b`, `s` and `.far`: 29, then 23 at 60%, then 19 at 32%.
class WheelText extends StatelessWidget {
  final String text;
  final int far;
  final Color color;
  const WheelText(
    this.text, {
    super.key,
    required this.far,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final (size, alpha) = switch (far) {
      0 => (29.0, 1.0),
      1 => (23.0, 0.6),
      _ => (19.0, 0.32),
    };
    return Center(
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: size,
          fontWeight: far == 0 ? FontWeight.w600 : FontWeight.w400,
          height: 1,
          color: color.withValues(alpha: alpha),
        ),
      ),
    );
  }
}
