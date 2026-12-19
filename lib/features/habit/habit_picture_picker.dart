import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/glass.dart';
import 'flow_widgets.dart';
import 'habit_picture.dart';

/// What a habit's picture control shows: the picture, the line under
/// "Change picture", and whether "Use suggestion" is offered. New habit and
/// Edit work it out from their own state with [HabitPictureChoice].
class HabitPictureChoice {
  /// The picture shown, and marked in the grid.
  final String shown;

  /// "Chosen: Gym", "Suggested: Run", "Picture: Default", or empty while
  /// the name is empty.
  final String caption;

  /// Picked by hand (or saved): "Use suggestion" brings back the name's match.
  final bool canUseSuggestion;

  const HabitPictureChoice._(this.shown, this.caption, this.canUseSuggestion);

  /// [picked] is the picture picked by hand or saved, null to follow [name].
  /// [suggested] marks a picked picture that only stands in for a
  /// suggestion: an older habit's name match. [unknown] is a saved key this
  /// app doesn't know: it shows Default and is never guessed over.
  factory HabitPictureChoice({
    required String name,
    String? picked,
    bool suggested = false,
    bool unknown = false,
  }) {
    final shown = unknown ? defaultPictureKey : picked ?? suggestPicture(name);
    final label = pictureByKey(shown)!.label;
    final caption = picked != null && !suggested && !unknown
        ? 'Chosen: $label'
        : name.trim().isEmpty
        ? ''
        : shown == defaultPictureKey
        ? 'Picture: Default'
        : 'Suggested: $label';
    return HabitPictureChoice._(shown, caption, picked != null);
  }
}

/// The picture control under a habit's name: the picture with "Change
/// picture" and its caption; tapping it opens a grid of the 17 pictures on
/// the same screen. Picking one closes the grid. [glass] gives the control
/// its own glass (New habit); in Edit it sits inside the name's card.
class HabitPicturePicker extends StatefulWidget {
  final HabitPictureChoice choice;
  final ValueChanged<String> onPick;
  final VoidCallback onUseSuggestion;
  final bool glass;
  const HabitPicturePicker({
    super.key,
    required this.choice,
    required this.onPick,
    required this.onUseSuggestion,
    this.glass = false,
  });

  @override
  State<HabitPicturePicker> createState() => _HabitPicturePickerState();
}

class _HabitPicturePickerState extends State<HabitPicturePicker> {
  bool _open = false;
  final _focus = FocusNode();
  final _gridKey = GlobalKey();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _toggle() {
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    setState(() => _open = !_open);
    if (!_open) return;
    // Bring the whole grid into view, as far as the screen allows.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final grid = _gridKey.currentContext;
      if (grid == null || !mounted) return;
      Scrollable.ensureVisible(
        grid,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: GlassMotion.of(context, GlassMotion.fast),
        curve: GlassMotion.curve,
      );
    });
  }

  void _close() {
    setState(() => _open = false);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final choice = widget.choice;
    final label = pictureByKey(choice.shown)!.label;
    final control = Focus(
      focusNode: _focus,
      child: Semantics(
        button: true,
        expanded: _open,
        label: 'Change picture, $label',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.98,
          onTap: _toggle,
          child: Padding(
            padding: widget.glass
                ? const EdgeInsets.all(12)
                : const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                HabitArt(choice.shown),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Change picture',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          choice.caption,
                          style: TextStyle(
                            fontSize: 13,
                            height: 18 / 13,
                            color: ink.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _open
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: ink.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.glass)
          DecoratedBox(
            decoration: BoxDecoration(
              color: ink.glass,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: GlassTokens.of(context).edge,
                width: 0.5,
              ),
            ),
            child: control,
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: ink.line, width: 0.5)),
            ),
            child: control,
          ),
        if (_open) ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Habit picture',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              _TextLink('Close', onTap: _close),
            ],
          ),
          _Grid(
            key: _gridKey,
            selected: choice.shown,
            onPick: (key) {
              HapticFeedback.selectionClick();
              widget.onPick(key);
              _close();
            },
          ),
        ],
        if (choice.canUseSuggestion)
          Align(
            alignment: Alignment.centerLeft,
            child: _TextLink(
              'Use suggestion',
              onTap: () {
                widget.onUseSuggestion();
                if (_open) _close();
              },
            ),
          ),
      ],
    );
  }
}

/// An underlined accent link with a 48 px tap height.
class _TextLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _TextLink(this.label, {required this.onTap});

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

/// The 17 pictures in 4 columns (3 on narrow screens and with large text),
/// Default last. The selected one has an accent outline and a tick badge.
class _Grid extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onPick;
  const _Grid({super.key, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final base = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF0A0A0A)
        : const Color(0xFFF2F2F7);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth < 306 || textScale > 1.3 ? 3 : 4;
        const gap = 4.0;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 10),
          child: Wrap(
            spacing: gap,
            runSpacing: 12,
            children: [
              for (final key in habitPictureKeys)
                SizedBox(
                  width: width,
                  child: _Cell(
                    pictureKey: key,
                    selected: key == selected,
                    accent: ink.accent,
                    onAccent: ink.onAccent,
                    base: base,
                    onTap: () => onPick(key),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Cell extends StatelessWidget {
  final String pictureKey;
  final bool selected;
  final Color accent, onAccent, base;
  final VoidCallback onTap;
  const _Cell({
    required this.pictureKey,
    required this.selected,
    required this.accent,
    required this.onAccent,
    required this.base,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final label = pictureByKey(pictureKey)!.label;
    return Semantics(
      button: true,
      selected: selected,
      label: selected ? '$label, selected' : label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            SizedBox.square(
              dimension: 56,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  if (selected)
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: accent, width: 2),
                      ),
                    ),
                  HabitArt(pictureKey, size: 48, radius: 11),
                  if (selected)
                    Positioned(
                      right: -2,
                      bottom: -1,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent,
                          border: Border.all(color: base),
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: onAccent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
