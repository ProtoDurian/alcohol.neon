import 'package:flutter/material.dart';

import '../../theme/glass.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';

/// The pieces of the New habit flow, sized as in the approved mockup: 21pt
/// glass cards of 74pt rows with a tinted icon tile, a bold title, a muted
/// line and a value on the right.

/// Icon tile colours from the mockup.
const tileAmber = Color(0xFFF59E0B);
const tileOrange = Color(0xFFF97316);
const tileViolet = Color(0xFFA78BFA);
const tileBlue = Color(0xFF60A5FA);
const tileTeal = Color(0xFF2DD4BF);

/// A rounded glass card holding [children] rows, with separators between.
class FlowCard extends StatelessWidget {
  final List<Widget> children;
  const FlowCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        color: t.fill,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: t.edge),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: t.separator),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A 38pt rounded square with [icon] in [color] over a 15% tint of it.
class FlowTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const FlowTile(this.icon, {super.key, this.color, this.size = 38});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final c = color ?? t.accent;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Light mode darkens the tile, as the mockup's brightness(0.72) does.
    final ink = dark ? c : Color.lerp(c, Colors.black, 0.28)!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(size == 38 ? 13 : 10),
      ),
      child: Icon(icon, color: ink, size: size == 38 ? 22 : 18),
    );
  }
}

/// One row of a [FlowCard]: tile, title, muted [subtitle], [value] on the
/// right. A row with no value shows the iOS chevron when tappable.
class FlowRow extends StatelessWidget {
  final Widget? tile;
  final String title;
  final String? subtitle;
  final String? value;

  /// Replaces [value], such as the lock before "Plans" or a check mark.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool compact;
  final String? semanticsLabel;

  const FlowRow({
    super.key,
    this.tile,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.compact = false,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final valueColor = dark
        ? theme.colorScheme.onSurface
        : const Color(0xFF065F46);
    final end =
        trailing ??
        (value == null
            ? null
            : ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.38,
                ),
                child: Text(
                  value!,
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: valueColor,
                  ),
                ),
              ));
    final chevron = onTap != null && end == null && isCupertino(context);
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 65 : 74),
      child: Padding(
        padding: compact
            ? const EdgeInsets.all(14)
            : const EdgeInsets.symmetric(horizontal: 15, vertical: 18),
        child: Row(
          children: [
            if (tile != null) ...[tile!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: compact ? 15 : 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: compact ? 13 : 14,
                        height: 1.4,
                        color: t.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (end != null) ...[const SizedBox(width: 12), end],
            if (chevron) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Pressable(onTap: onTap, scale: 0.98, child: row),
    );
  }
}

/// The bold 14pt label above a card, such as "Habit name".
class FlowLabel extends StatelessWidget {
  final String text;
  const FlowLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 32, 2, 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// A muted 15pt paragraph.
class FlowText extends StatelessWidget {
  final String text;
  final double top;
  final Color? color;
  final bool bold;
  const FlowText(
    this.text, {
    super.key,
    this.top = 12,
    this.color,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 15,
        height: 1.5,
        color: color ?? GlassTokens.of(context).muted,
        fontWeight: bold ? FontWeight.w600 : null,
      ),
    ),
  );
}

/// The full-width call to action: emerald, or [alt] grey, or [remove] red
/// text. 52pt tall, rounded 17 on iOS and a pill on Android.
class FlowButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool alt;
  final bool remove;
  final bool busy;
  final IconData? icon;
  const FlowButton({
    super.key,
    required this.label,
    this.onPressed,
    this.alt = false,
    this.remove = false,
    this.busy = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final red = dark ? const Color(0xFFFDA4AF) : const Color(0xFFB91C1C);
    final fg = remove
        ? red
        : alt
        ? theme.colorScheme.onSurface
        : t.onAccent;
    final bg = remove
        ? Colors.transparent
        : alt
        ? t.separator
        : t.accent;
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: busy ? label : null,
      excludeSemantics: busy,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        child: AnimatedOpacity(
          duration: GlassMotion.of(context, GlassMotion.fast),
          opacity: onPressed == null ? 0.45 : 1,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(
                isCupertino(context) ? 17 : 30,
              ),
            ),
            child: busy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: fg,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(label, style: _style(theme, fg)),
                    ],
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, color: fg, size: 22),
                        const SizedBox(width: 6),
                      ],
                      Text(label, style: _style(theme, fg)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  TextStyle? _style(ThemeData theme, Color fg) => theme.textTheme.titleMedium
      ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: fg);
}

/// A plain text button, such as the header's Close or a sheet's Cancel.
class FlowTextButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const FlowTextButton(this.label, {super.key, this.onPressed});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Pressable(
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(fontSize: 16),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A sheet of the flow: a 22pt title with Cancel beside it, then [children].
Future<T?> showFlowSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext sheet) children,
  String cancelLabel = 'Cancel',
}) => showGlassSheet<T>(
  context,
  (sheet) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheet).height * 0.88,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(sheet).textTheme.titleLarge?.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      height: 1.2,
                    ),
                  ),
                ),
                FlowTextButton(
                  cancelLabel,
                  onPressed: () => Navigator.of(sheet).pop(),
                ),
              ],
            ),
            ...children(sheet),
          ],
        ),
      ),
    ),
  ),
);

/// The space above a sheet's button, as in the mockup.
const sheetGap = SizedBox(height: 12);
