import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/glass.dart';

/// One tab of a [GlassTabBar]. [badge] shows a small red dot on the icon,
/// read to screen readers as [badgeLabel].
class GlassTab {
  final IconData icon;
  final String label;
  final bool badge;
  final String? badgeLabel;
  const GlassTab(this.icon, this.label, {this.badge = false, this.badgeLabel});
}

/// The home tabs: a frosted bar along the bottom edge. Content scrolls under
/// it, so it uses a real backdrop blur.
class GlassTabBar extends StatelessWidget {
  final List<GlassTab> tabs;
  final int index;
  final ValueChanged<int> onTap;
  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onTap,
  });

  static const height = 56.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.strongFill,
            border: Border(top: BorderSide(color: t.separator, width: 0.5)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: height,
              child: Row(
                children: [
                  for (final (i, tab) in tabs.indexed)
                    Expanded(
                      child: Semantics(
                        container: true,
                        button: true,
                        selected: i == index,
                        label: tab.badge && tab.badgeLabel != null
                            ? '${tab.label}. ${tab.badgeLabel}'
                            : tab.label,
                        excludeSemantics: true,
                        child: Pressable(
                          scale: 0.94,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onTap(i);
                          },
                          child: ColoredBox(
                            // Transparent, so the whole cell takes the tap.
                            color: Colors.transparent,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      tab.icon,
                                      size: 24,
                                      color: i == index ? t.accent : t.muted,
                                    ),
                                    if (tab.badge)
                                      Positioned(
                                        top: -1,
                                        right: -4,
                                        child: Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: theme.colorScheme.error,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tab.label,
                                  maxLines: 1,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 11,
                                    fontWeight: i == index
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: i == index ? t.accent : t.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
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
