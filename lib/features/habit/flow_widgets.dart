import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/glass.dart';
import '../../widgets/glass_page.dart';
import 'habit_draft.dart';

/// The pieces of New habit, Option A (Guided). Everything you can tap has an
/// edge and a fill (a chip, a wide button) or an underline (a text link);
/// plain text has neither.

/// Option A's colours for the current theme.
class FlowInk {
  final Color accent, onAccent, solid, glass, line, muted, red, gold, icon;
  const FlowInk._(
    this.accent,
    this.onAccent,
    this.solid,
    this.glass,
    this.line,
    this.muted,
    this.red,
    this.gold,
    this.icon,
  );

  static const _dark = FlowInk._(
    Color(0xFF34D399),
    Color(0xFF052E1B),
    Color(0xB81C1C1E),
    Color(0x801C1C1E),
    Color(0x20FFFFFF),
    Color(0xFFD2D7DF),
    Color(0xFFFDA4AF),
    Color(0xFFFBBF24),
    Color(0xFF34D399),
  );
  static const _light = FlowInk._(
    Color(0xFF059669),
    Colors.white,
    Color(0xC7FFFFFF),
    Color(0x8CFFFFFF),
    Color(0x243C3C43),
    Color(0xFF454954),
    Color(0xFFB91C1C),
    Color(0xFF854D0E),
    Color(0xFF036343),
  );

  /// The ink for the current theme, with the accent the user chose on Me.
  static FlowInk of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = scheme.brightness == Brightness.dark ? _dark : _light;
    return FlowInk._(
      scheme.tertiary,
      scheme.onTertiary,
      b.solid,
      b.glass,
      b.line,
      b.muted,
      b.red,
      b.gold,
      scheme.tertiary,
    );
  }
}

const _shadow = [
  BoxShadow(color: Color(0x0A08172F), blurRadius: 14, offset: Offset(0, 4)),
];

/// A chip that is on or off: an accent edge, tint and ✓ when on. [round]
/// is a day of the week: a filled circle when on, no ✓.
class Pick extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;
  final bool expand;
  final String? semanticsLabel;

  /// False for a part of a value, such as AM or PM: no ✓ when on.
  final bool tick;
  const Pick(
    this.label, {
    super.key,
    required this.selected,
    this.onTap,
    this.leading,
    this.expand = false,
    this.semanticsLabel,
    this.tick = true,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final android = !isCupertino(context);
    final fill = selected
        ? Color.alphaBlend(ink.accent.withValues(alpha: 0.2), ink.solid)
        : ink.solid;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(android ? 22 : 16),
            border: Border.all(color: selected ? ink.accent : ink.line),
            boxShadow: _shadow,
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected && tick) ...[
                Text('✓', style: TextStyle(color: ink.accent, fontSize: 14)),
                const SizedBox(width: 4),
              ],
              if (leading != null) ...[leading!, const SizedBox(width: 4)],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 7 day buttons in 2 rows, 4 then 3, with short names: Mon to Sun.
/// The same grid is on New habit and Edit habit.
class WeekdayGrid extends StatelessWidget {
  final Set<String> days;
  final ValueChanged<String> onTap;
  const WeekdayGrid({super.key, required this.days, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final fg = DefaultTextStyle.of(context).style.color;
    Widget day(int i) {
      final (key, short) = weekDays[i];
      final on = days.contains(key);
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: key,
          excludeSemantics: true,
          child: Pressable(
            onTap: () => onTap(key),
            child: AnimatedContainer(
              duration: GlassMotion.of(context, GlassMotion.fast),
              curve: GlassMotion.curve,
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? ink.accent : ink.glass,
                borderRadius: BorderRadius.circular(10),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  short,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: on ? ink.onAccent : fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget row(List<int> at) => Row(
      children: [
        for (final (n, i) in at.indexed) ...[
          if (n > 0) const SizedBox(width: 8),
          day(i),
        ],
        // The second row keeps the first row's column widths.
        if (at.length < 4) ...[
          const SizedBox(width: 8),
          const Expanded(child: SizedBox()),
        ],
      ],
    );
    return Column(
      children: [
        row(const [0, 1, 2, 3]),
        const SizedBox(height: 10),
        row(const [4, 5, 6]),
      ],
    );
  }
}

/// Chips that wrap onto more lines.
class PickWrap extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const PickWrap(this.children, {super.key, this.gap = 6});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Wrap(spacing: gap, runSpacing: gap, children: children),
  );
}

/// Chips that share one line equally.
class PickRow extends StatelessWidget {
  final List<Widget> children;
  const PickRow(this.children, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(child: c),
        ],
      ],
    ),
  );
}

/// A wide button with an edge, for an action in the page: Scan your tag
/// now, Move here, Invite a friend.
class HeroButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool danger;
  final bool soft;
  const HeroButton(
    this.label, {
    super.key,
    this.icon,
    this.onTap,
    this.danger = false,
    this.soft = false,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: soft ? ink.glass : ink.solid,
              borderRadius: BorderRadius.circular(
                isCupertino(context) ? 16 : 24,
              ),
              border: Border.all(color: ink.line),
              boxShadow: _shadow,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 21, color: ink.icon),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: danger ? ink.red : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An underlined text link: Skip, Change, Remove money, Discard.
class LinkButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool danger;
  const LinkButton(this.label, {super.key, this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final color = danger ? ink.red : DefaultTextStyle.of(context).style.color;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: TextStyle(
              fontSize: danger ? 15 : 16,
              fontWeight: FontWeight.w600,
              color: color,
              decoration: TextDecoration.underline,
              decorationColor: color,
              decorationThickness: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// The page heading.
class GuidedTitle extends StatelessWidget {
  final String text;
  final bool center;
  const GuidedTitle(this.text, {super.key, this.center = false});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 15),
      child: Semantics(
        header: true,
        child: Text(
          text,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontSize: (w * 0.077).clamp(25, 31),
            fontWeight: FontWeight.w700,
            letterSpacing: -0.9,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// A section label: Habit time, NFC tag, Accepted friends.
class GuidedLabel extends StatelessWidget {
  final String text;
  const GuidedLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// Plain muted text: nothing to tap.
class GuidedText extends StatelessWidget {
  final String text;
  final Color? color;
  final bool bold;
  final double size;
  const GuidedText(
    this.text, {
    super.key,
    this.color,
    this.bold = false,
    this.size = 15,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
    child: Text(
      text,
      style: TextStyle(
        fontSize: size,
        height: 1.42,
        color: color ?? FlowInk.of(context).muted,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      ),
    ),
  );
}

/// The tilted glass stamp above a page title.
class Stamp extends StatelessWidget {
  final IconData icon;
  const Stamp(this.icon, {super.key});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return ExcludeSemantics(
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: MediaQuery.sizeOf(context).height < 740 ? 7 : 28,
          ),
          child: Transform.rotate(
            angle: -6 * math.pi / 180,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: ink.line),
                gradient: LinearGradient(
                  begin: const Alignment(-0.5, -1),
                  end: const Alignment(0.5, 1),
                  colors: [const Color(0x4434D399), ink.glass],
                ),
              ),
              child: Icon(icon, size: 46, color: ink.icon),
            ),
          ),
        ),
      ),
    );
  }
}

/// The filled button at the bottom: Next, Create habit, Back to review.
class CtaButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  const CtaButton(this.label, {super.key, this.onTap, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final enabled = onTap != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: enabled ? onTap : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: onTap == null ? 0.45 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ink.accent,
              borderRadius: BorderRadius.circular(
                isCupertino(context) ? 17 : 30,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2202271D),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: busy
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: ink.onAccent,
                    ),
                  )
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: ink.onAccent,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The step bar: one segment per step, filled up to [at].
class StepBar extends StatelessWidget {
  final int count;
  final int at;
  const StepBar({super.key, required this.count, required this.at});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Semantics(
      label: 'Step ${at + 1} of $count',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= at ? ink.accent : ink.line,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A text field styled as Option A's: name, charity search, amount.
class GuidedField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final String label;
  final double size;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  final bool autofocus;
  final TextCapitalization capitalization;
  const GuidedField({
    super.key,
    required this.controller,
    required this.hint,
    required this.label,
    this.focusNode,
    this.size = 21,
    this.keyboard,
    this.action,
    this.onSubmitted,
    this.onChanged,
    this.maxLength,
    this.autofocus = false,
    this.capitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    OutlineInputBorder edge(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: c, width: w),
    );
    // Merged, so the field itself carries the label, not a node beside it.
    return MergeSemantics(
      child: Semantics(
        label: label,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: autofocus,
          maxLength: maxLength,
          keyboardType: keyboard,
          textInputAction: action,
          textCapitalization: capitalization,
          onSubmitted: onSubmitted,
          onChanged: onChanged,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: ink.muted, fontWeight: FontWeight.w600),
            counterText: '',
            filled: true,
            fillColor: ink.solid,
            contentPadding: const EdgeInsets.all(17),
            border: edge(ink.line),
            enabledBorder: edge(ink.line),
            focusedBorder: edge(ink.accent, 2),
          ),
        ),
      ),
    );
  }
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
