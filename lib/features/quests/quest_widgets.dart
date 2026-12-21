import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/circle_repository.dart';
import '../../theme/glass.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/glass_list.dart';
import '../friends/friends_view.dart';

/// The friend quest screens' tints beside the emerald accent, from the
/// approved mockup: blue for people and protection, amber for streaks and
/// stakes, red for leaving.
class QuestColors {
  final Color green;
  final Color blue;
  final Color amber;
  final Color red;
  const QuestColors._(this.green, this.blue, this.amber, this.red);

  static QuestColors of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final t = GlassTokens.of(context);
    return dark
        ? QuestColors._(
            t.accent,
            const Color(0xFF81BDFF),
            const Color(0xFFFFB432),
            const Color(0xFFFF8686),
          )
        : QuestColors._(
            t.accent,
            const Color(0xFF215CC5),
            const Color(0xFFAC5700),
            const Color(0xFFC12B32),
          );
  }
}

/// The page's own big heading, with an optional widget on the right.
class QuestTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final TextAlign? align;
  const QuestTitle(this.text, {super.key, this.trailing, this.align});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 14),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            textAlign: align,
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              fontSize: 33,
              height: 1.12,
              letterSpacing: -1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    ),
  );
}

/// A 22 pt heading inside a page, such as "Your walk is due today".
class QuestHeadline extends StatelessWidget {
  final String text;
  final EdgeInsets padding;
  const QuestHeadline(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.only(top: 18),
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontSize: 22,
        height: 1.22,
        letterSpacing: -0.55,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// A muted sentence that explains what is around it.
class QuestText extends StatelessWidget {
  final String text;
  final TextAlign? align;
  const QuestText(this.text, {super.key, this.align});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 13),
    child: Text(
      text,
      textAlign: align,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 15,
        height: 1.42,
        color: GlassTokens.of(context).muted,
      ),
    ),
  );
}

/// A soft emerald box with a rule or a result, such as "You joined the
/// circle. No habit or charge."
class QuestNotice extends StatelessWidget {
  final String? text;
  final Widget? child;
  const QuestNotice({super.key, this.text, this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF34D399).withValues(alpha: 0.125),
        borderRadius: BorderRadius.circular(14),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        child: child ?? Text(text ?? ''),
      ),
    );
  }
}

/// A glass card of rows with separators, like [GlassSection] without its
/// heading space.
class QuestCard extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets margin;
  const QuestCard(
    this.children, {
    super.key,
    this.margin = const EdgeInsets.symmetric(vertical: 9),
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: margin,
      child: Glass(
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 0.5, color: t.separator),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// [IconTile] in a quest tint.
Widget questTile(IconData icon, Color color) => IconTile(icon, color);

/// Overlapping faces, such as a circle's members. Decoration only: screen
/// readers skip it, since the text beside it names the people.
class AvatarStack extends StatelessWidget {
  final List<String> names;
  final double size;
  const AvatarStack(this.names, {super.key, this.size = 35});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ring = dark ? const Color(0xFF0A0A0A) : const Color(0xFFF2F2F7);
    final shown = names.take(4).toList();
    const overlap = 7.0;
    final face = size + 4;
    return ExcludeSemantics(
      child: SizedBox(
        width: shown.isEmpty ? 0 : face + (shown.length - 1) * (face - overlap),
        height: face,
        child: Stack(
          children: [
            for (final (i, n) in shown.indexed)
              Positioned(
                left: i * (face - overlap),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: ring,
                    shape: BoxShape.circle,
                  ),
                  child: FriendAvatar(n, size: size),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The 6 pt progress bar under a challenge.
class QuestMeter extends StatelessWidget {
  final double value;
  const QuestMeter(this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 6,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: t.track),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value.clamp(0, 1),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(20),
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

/// A round tick box for picking people.
class QuestCheck extends StatelessWidget {
  final bool on;
  const QuestCheck(this.on, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return AnimatedContainer(
      duration: GlassMotion.of(context, GlassMotion.fast),
      width: 27,
      height: 27,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? t.accent : Colors.transparent,
        border: Border.all(color: on ? t.accent : t.muted, width: 1.5),
      ),
      child: on ? Icon(Icons.check_rounded, size: 18, color: t.onAccent) : null,
    );
  }
}

/// Equal choices in a grey track, the chosen one emerald: days of the week,
/// weeks, amounts.
class QuestSegments extends StatelessWidget {
  final List<String> labels;
  final bool Function(int) selected;
  final ValueChanged<int> onTap;
  final List<String>? semantics;
  const QuestSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onTap,
    this.semantics,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.track,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final (i, l) in labels.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                button: true,
                selected: selected(i),
                label: semantics?[i] ?? l,
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => onTap(i),
                  scale: 0.96,
                  child: AnimatedContainer(
                    duration: GlassMotion.of(context, GlassMotion.fast),
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected(i) ? t.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Text(
                      l,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: selected(i)
                            ? t.onAccent
                            : Theme.of(context).colorScheme.onSurface,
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

/// The 5 short bars at the top of Create challenge.
class QuestSteps extends StatelessWidget {
  final int index;
  final int count;
  const QuestSteps(this.index, {super.key, this.count = 5});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 20),
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i <= index ? t.accent : t.track,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A card that opens a page: a tile and faces on top, then a title and a
/// line, such as the owner link's circle card.
class QuestHero extends StatelessWidget {
  final Widget tile;
  final List<String> faces;
  final String title;
  final String? subtitle;
  const QuestHero({
    super.key,
    required this.tile,
    this.faces = const [],
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Glass(
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [tile, if (faces.isNotEmpty) AvatarStack(faces)],
          ),
          QuestHeadline(title, padding: const EdgeInsets.only(top: 14)),
          if (subtitle != null) QuestText(subtitle!),
        ],
      ),
    ),
  );
}

/// A full-card message with the mascot: an expired link, a cancelled
/// challenge, an empty list.
class MascotCard extends StatelessWidget {
  final String title;
  final String? body;
  final List<Widget> actions;
  final double mascot;
  const MascotCard({
    super.key,
    required this.title,
    this.body,
    this.actions = const [],
    this.mascot = 112,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Glass(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          SizedBox(height: mascot < 100 ? 0 : 12),
          Image.asset(
            'assets/brand/mascot.png',
            width: mascot,
            excludeFromSemantics: true,
          ),
          SizedBox(height: mascot < 100 ? 8 : 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontSize: 22,
              letterSpacing: -0.55,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (body != null) QuestText(body!, align: TextAlign.center),
          for (final a in actions) a,
        ],
      ),
    ),
  );
}

/// Full-width buttons in the mockup's three weights.
Widget primaryButton(
  String label,
  VoidCallback? onTap, {
  bool busy = false,
  IconData? icon,
}) => Padding(
  padding: const EdgeInsets.only(top: 9),
  child: SizedBox(
    width: double.infinity,
    child: GlassButton(label: label, onPressed: onTap, busy: busy, icon: icon),
  ),
);

Widget secondaryButton(String label, VoidCallback? onTap) => Padding(
  padding: const EdgeInsets.only(top: 9),
  child: SizedBox(
    width: double.infinity,
    child: GlassButton(label: label, onPressed: onTap, secondary: true),
  ),
);

Widget textButton(
  String label,
  VoidCallback? onTap, {
  bool destructive = false,
}) => SizedBox(
  width: double.infinity,
  child: GlassTextButton(
    large: true,
    label: label,
    onPressed: onTap,
    destructive: destructive,
  ),
);

/// A red-tinted confirm button for leaving or removing.
class DangerButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  const DangerButton(
    this.label,
    this.onPressed, {
    super.key,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final red = QuestColors.of(context).red;
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          onTap: busy ? null : onPressed,
          scale: 0.96,
          child: Container(
            height: 50,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: const Color(0xFFFF5757).withValues(alpha: 0.12),
            ),
            child: busy
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: red,
                    ),
                  )
                : Text(
                    label,
                    style: TextStyle(
                      color: red,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// A small grey or emerald pill at the end of a team row: Nudge, Nudged.
class QuestPill extends StatelessWidget {
  final String label;
  final bool green;
  final IconData? icon;
  const QuestPill(this.label, {super.key, this.green = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final color = green ? t.accent : t.muted;
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: t.track),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// A muted status at the end of a row: "Due today", "Pending".
class QuestStatus extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;
  const QuestStatus(this.label, {super.key, this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final c = color ?? GlassTokens.of(context).muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: c),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: c),
        ),
      ],
    );
  }
}

/// A person row with their face.
Widget personRow(
  UserRef u, {
  String? subtitle,
  Widget? trailing,
  VoidCallback? onTap,
  bool me = false,
}) => GlassRow(
  leading: FriendAvatar(me ? 'You' : u.username, size: 39),
  title: me ? 'You' : u.username,
  subtitle: subtitle,
  trailing: trailing,
  onTap: onTap,
  large: true,
);

/// A sheet's heading and body in the glass sheet: title, content, and
/// Cancel at the bottom unless [cancel] is false.
class QuestSheet extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool cancel;
  const QuestSheet({
    super.key,
    required this.title,
    required this.children,
    this.cancel = true,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          QuestHeadline(title, padding: const EdgeInsets.only(bottom: 6)),
          ...children,
          if (cancel)
            textButton('Cancel', () => Navigator.of(context).maybePop()),
        ],
      ),
    ),
  );
}

/// The user's display name in lists: "You" for the caller.
String who(UserRef u, String me) => u.userId == me ? 'You' : u.username;

/// Loads [load] once and shows [builder] with the value, a loader meanwhile,
/// and the problem with Retry on failure. [builder] gets `reload` for after
/// an action changes the data.
class QuestLoad<T> extends StatefulWidget {
  final Future<Result<T>> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload)
  builder;

  /// The page around the loader and the error, given its children.
  final Widget Function(List<Widget> children) page;
  const QuestLoad({
    super.key,
    required this.load,
    required this.builder,
    required this.page,
  });

  @override
  State<QuestLoad<T>> createState() => _QuestLoadState<T>();
}

class _QuestLoadState<T> extends State<QuestLoad<T>> {
  T? _value;
  Problem? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final res = await widget.load();
    if (!mounted) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          _value = value;
          _error = null;
        case Err(:final problem):
          _error = problem;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    if (v != null) return widget.builder(context, v, _reload);
    return widget.page([
      if (_error case final e?)
        GlassBanner(
          icon: Icons.cloud_off_rounded,
          title: e.displayMessage,
          error: true,
          action: GlassTextButton(
            large: true,
            label: 'Retry',
            onPressed: () {
              setState(() => _error = null);
              _reload();
            },
          ),
        )
      else
        const SizedBox(height: 320, child: AppLoader()),
    ]);
  }
}
