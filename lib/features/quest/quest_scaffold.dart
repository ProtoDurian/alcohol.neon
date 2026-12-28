import 'package:flutter/material.dart';

import '../../theme/glass.dart';
import 'quest_style.dart';

/// A quest screen on the paper backdrop. A home tab has a large [title] and
/// an optional [action] icon at its right; a pushed screen has a back chevron
/// and a small title, as in the mockup's `.nav`. [dock] pins buttons to the
/// bottom.
class QuestScaffold extends StatelessWidget {
  final String title;
  final bool tab;
  final List<Widget> children;
  final Widget? action;
  final Widget? dock;
  final Future<void> Function()? onRefresh;

  /// For a pushed screen: what the chevron does, defaulting to going back.
  final VoidCallback? onBack;

  const QuestScaffold({
    super.key,
    required this.title,
    required this.children,
    this.tab = false,
    this.action,
    this.dock,
    this.onRefresh,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final pad = MediaQuery.paddingOf(context);
    final header = tab
        ? SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Semantics(
                      header: true,
                      child: Text(title, style: QuestText.title(k)),
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          )
        : SizedBox(
            height: 44,
            child: Row(
              children: [
                Transform.translate(
                  offset: const Offset(-10, 0),
                  child: IconButton(
                    tooltip: 'Back',
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      color: k.acc,
                      size: 30,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                  ),
                ),
                Expanded(
                  child: Transform.translate(
                    offset: const Offset(-10, 0),
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: k.ink,
                        ),
                      ),
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          );
    Widget list = ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        pad.top + 4,
        16,
        // Tabs scroll under the tab bar; a dock has its own space.
        dock == null ? pad.bottom + (tab ? 96 : 24) : 16,
      ),
      children: [header, ...children],
    );
    if (onRefresh case final refresh?) {
      list = RefreshIndicator(onRefresh: refresh, child: list);
    }
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: list,
        bottomNavigationBar: dock == null
            ? null
            : Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, pad.bottom + 12),
                // Only as tall as the dock: a centred button would fill it.
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [dock!],
                ),
              ),
      ),
    );
  }
}

/// The mockup's `.btn` and `.btn.two`: the main button and the light one,
/// full width, 50 tall, with a grain.
class QuestButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// A glyph before the label, such as QuestGlyph(chat); drawn in the
  /// label's colour.
  final Widget? leading;
  final bool secondary;
  final bool busy;
  const QuestButton(
    this.label, {
    super.key,
    this.onPressed,
    this.icon,
    this.leading,
    this.secondary = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final fill = secondary ? k.button2 : k.acc;
    final ink = secondary ? k.ink : k.on;
    final edge = secondary ? k.button2Edge : k.edge;
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: ExcludeSemantics(
        child: Pressable(
          onTap: enabled ? onPressed : null,
          child: Opacity(
            opacity: onPressed == null ? 0.5 : 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              width: double.infinity,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(13),
                border: Border(
                  top: BorderSide(
                    color: secondary ? k.rim : const Color(0x47FFFFFF),
                  ),
                ),
                boxShadow: [
                  BoxShadow(color: edge, offset: const Offset(0, 1.5)),
                  const BoxShadow(
                    color: Color(0x2614304A),
                    offset: Offset(0, 2),
                    blurRadius: 4,
                  ),
                  BoxShadow(
                    color: Color(secondary ? 0x5214304A : 0x8014304A),
                    offset: Offset(0, secondary ? 5 : 10),
                    blurRadius: secondary ? 12 : 24,
                    spreadRadius: secondary ? -5 : -10,
                  ),
                ],
              ),
              child: busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: ink,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 20, color: ink),
                          const SizedBox(width: 8),
                        ],
                        if (leading case final l?) ...[
                          IconTheme(
                            data: IconThemeData(color: ink, size: 22),
                            child: DefaultTextStyle.merge(
                              style: TextStyle(color: ink),
                              child: l,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            // The v5 mockup's `.go`: 17, 1.3.
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                              color: ink,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mockup's `.sheet`: a glass sheet from the bottom with a grab bar, a
/// centred [title] and [children]. Completes with what the sheet pops.
///
/// With [close] (Start a quest), the header is the v5 one: a close X at the
/// right, a 20 point title, and a round back button when [back] is given.
Future<T?> showQuestSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext) children,
  bool close = false,
  VoidCallback? back,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x61141423),
    builder: (ctx) {
      final k = QuestInk.of(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Container(
          decoration: BoxDecoration(
            color: k.glass,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x3314304A),
                offset: Offset(0, -8),
                blurRadius: 30,
              ),
            ],
          ),
          padding: EdgeInsets.fromLTRB(
            close ? 18 : 20,
            10,
            close ? 18 : 20,
            (close ? 14 : 18) + MediaQuery.paddingOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 5,
                    margin: EdgeInsets.only(bottom: close ? 8 : 12),
                    decoration: BoxDecoration(
                      color: k.dash.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (close)
                  QuestSheetHeader(
                    title: title,
                    back: back,
                    close: () => Navigator.of(ctx).pop(),
                  )
                else
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: QuestText.heading(
                        k,
                      ).copyWith(fontSize: 22, letterSpacing: -0.4),
                    ),
                  ),
                ...children(ctx),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// The mockup's `.chip`: a 44 tall choice with an optional picture.
class QuestChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Widget? leading;
  final VoidCallback? onTap;
  final TextStyle? style;
  final double minHeight;
  final bool center;
  const QuestChip(
    this.label, {
    super.key,
    this.selected = false,
    this.leading,
    this.onTap,
    this.style,
    this.minHeight = 44,
    this.center = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final radius = BorderRadius.circular(12);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: Material(
          color: selected ? k.pop : k.glass,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? k.acc : k.sep,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Container(
              constraints: BoxConstraints(minHeight: minHeight),
              padding: EdgeInsets.fromLTRB(leading == null ? 14 : 6, 0, 14, 0),
              child: Row(
                mainAxisSize: center ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leading case final l?) ...[l, const SizedBox(width: 8)],
                  Text(
                    label,
                    style:
                        style ??
                        TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: k.ink,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mockup's `.seg`: two or three tabs in a flat well.
class QuestSegment extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  const QuestSegment({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: k.flat,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                label: labels[i],
                child: ExcludeSemantics(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == selected ? k.glass : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: i == selected ? k.shadow : null,
                      ),
                      child: Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: i == selected ? k.ink : k.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The mockup's `.sw`: a 51 by 31 switch. [locked] shows it on and faded.
class QuestSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final bool locked;
  const QuestSwitch({
    super.key,
    required this.value,
    required this.label,
    this.onChanged,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final on = value || locked;
    return Semantics(
      toggled: on,
      enabled: !locked && onChanged != null,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: locked || onChanged == null ? null : () => onChanged!(!value),
          child: SizedBox(
            width: 51,
            height: 44,
            child: Center(
              child: Opacity(
                opacity: locked ? 0.55 : 1,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 51,
                  height: 31,
                  padding: const EdgeInsets.all(2),
                  alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: on ? k.acc : k.track,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Container(
                    width: 27,
                    height: 27,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on && k.dark ? k.on : Colors.white,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x40000000),
                          offset: Offset(0, 1),
                          blurRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mockup's `.set`: one settings line, at least 52 tall, with an
/// optional icon, a label and what sits at its right.
class QuestSetRow extends StatelessWidget {
  final Widget? leading;
  final Widget label;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  const QuestSetRow({
    super.key,
    required this.label,
    this.leading,
    this.trailing,
    this.onTap,
    this.divider = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    Widget row = Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        border: divider ? Border(top: BorderSide(color: k.sep)) : null,
      ),
      child: Row(
        children: [
          if (leading case final l?) ...[l, const SizedBox(width: 10)],
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: k.ink,
              ),
              child: label,
            ),
          ),
          if (trailing case final t?) ...[const SizedBox(width: 10), t],
        ],
      ),
    );
    if (onTap != null) row = InkWell(onTap: onTap, child: row);
    return row;
  }
}

/// The mockup's `.lock`: a small amber plan badge, such as "Pro".
class QuestLock extends StatelessWidget {
  final String text;
  const QuestLock(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: k.amber,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: k.amberInk,
        ),
      ),
    );
  }
}

/// The mockup's `.txt`: a text button, 44 tall, in the accent.
class QuestTextButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const QuestTextButton(this.label, {super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      button: true,
      label: label,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: k.acc,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The v5 mockup's `.hd` and `.sh`: a round back button or nothing, a centred
/// title, and a close X, each 44 square.
class QuestSheetHeader extends StatelessWidget {
  final String title;
  final VoidCallback? back;
  final VoidCallback? close;
  final double size;
  const QuestSheetHeader({
    super.key,
    required this.title,
    this.back,
    this.close,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Transform.translate(
      offset: const Offset(0, -2),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            Transform.translate(
              offset: const Offset(-6, 0),
              child: back == null
                  ? const SizedBox(width: 44)
                  : QuestRoundButton(
                      tooltip: 'Back',
                      onTap: back!,
                      icon: Icons.chevron_left_rounded,
                    ),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: size,
                    fontWeight: FontWeight.w600,
                    color: k.ink,
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(6, 0),
              child: close == null
                  ? const SizedBox(width: 44)
                  : IconButton(
                      tooltip: 'Close',
                      onPressed: close,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: Icon(Icons.close_rounded, color: k.ink, size: 26),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The mockup's `.rb`: a 44 round button with a hairline ring.
class QuestRoundButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onTap;
  final IconData icon;
  const QuestRoundButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: k.dark ? const Color(0x801C1C1E) : const Color(0x8CFFFFFF),
              border: Border.all(
                color: k.dark
                    ? const Color(0x20FFFFFF)
                    : const Color(0x243C3C43),
              ),
            ),
            child: Icon(icon, color: k.ink, size: 28),
          ),
        ),
      ),
    );
  }
}
