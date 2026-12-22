import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/auth_service.dart';

import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';

/// Wisp's still pictures for the billing screens. The animated Wisp
/// (alcohol.neon#136) isn't merged, so each move uses its still pose.
enum WispPose { cheer, hello, nap, puzzled, search, sit, wave }

class WispPicture extends StatelessWidget {
  final WispPose pose;
  final double height;
  const WispPicture(this.pose, {super.key, this.height = 200});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/wisp/${pose.name}.webp',
    height: height,
    fit: BoxFit.contain,
    alignment: Alignment.bottomCenter,
    excludeFromSemantics: true,
  );
}

/// Wisp's handwriting, for happy titles such as "You're on Pro!".
TextStyle happyTitle(BuildContext context) => TextStyle(
  fontFamily: 'Gaegu',
  fontWeight: FontWeight.w700,
  fontSize: 36,
  height: 1.05,
  color: Theme.of(context).colorScheme.onSurface,
);

/// A full screen with Wisp standing on one glass card: a title, a line, and
/// its actions. Checking, success, waiting and error screens use it.
class BillingMessagePage extends StatelessWidget {
  final WispPose wisp;
  final String title;
  final String body;

  /// The title in Wisp's handwriting.
  final bool happy;

  /// A spinner under the text, while something is checked.
  final bool busy;

  /// Shows a back button. False on screens the person shouldn't leave by
  /// going back, such as "Checking your purchase".
  final bool back;

  /// Lines with a tick, such as what the new plan includes.
  final List<String> ticks;

  /// Text between the body and the actions.
  final String? note;
  final List<Widget> actions;

  const BillingMessagePage({
    super.key,
    required this.wisp,
    required this.title,
    required this.body,
    this.happy = false,
    this.busy = false,
    this.back = true,
    this.ticks = const [],
    this.note,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final nap = wisp == WispPose.nap;
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          automaticallyImplyLeading: back,
          leading: back ? const GlassBackButton() : const SizedBox.shrink(),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Transform.translate(
                    offset: Offset(0, nap ? 20 : 14),
                    child: WispPicture(wisp, height: nap ? 150 : 200),
                  ),
                  Glass(
                    radius: const BorderRadius.all(Radius.circular(28)),
                    padding: const EdgeInsets.fromLTRB(20, 30, 20, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: happy
                              ? happyTitle(context)
                              : theme.textTheme.headlineSmall?.copyWith(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                  letterSpacing: -0.4,
                                ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          body,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: t.muted,
                            fontSize: 17,
                          ),
                        ),
                        if (busy) ...[
                          const SizedBox(height: 12),
                          Center(
                            child: SizedBox.square(
                              dimension: 26,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: t.accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (ticks.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          for (final x in ticks)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_rounded,
                                    size: 22,
                                    color: t.accent,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(x)),
                                ],
                              ),
                            ),
                        ],
                        if (note != null) ...[
                          const SizedBox(height: 10),
                          Text(note!, textAlign: TextAlign.center),
                        ],
                        if (actions.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          ...actions,
                        ],
                      ],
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

/// The back control the glass pages use, for screens built on a plain
/// Scaffold.
class GlassBackButton extends StatelessWidget {
  const GlassBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).maybePop();
    if (!isCupertino(context)) {
      return IconButton(
        tooltip: 'Back',
        onPressed: close,
        color: Theme.of(context).colorScheme.onSurface,
        icon: const Icon(Icons.arrow_back_rounded),
      );
    }
    return Center(
      child: GlassIconButton(
        icon: Icons.chevron_left_rounded,
        label: 'Back',
        size: 26,
        onTap: close,
      ),
    );
  }
}

/// "Your plan" with the plan's name and its next date. Screens 2.7 and 4.x.
class PlanCard extends StatelessWidget {
  final String name;
  final String? line;
  final bool free;
  const PlanCard({super.key, required this.name, this.line, this.free = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: t.muted,
      fontSize: 14,
    );
    return Glass(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: free ? const Color(0xFF71717A) : const Color(0xFFB9700A),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              size: 24,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your plan', style: small),
                Text(
                  name,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontSize: 23,
                    height: 1.2,
                    letterSpacing: -0.4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (line != null) Text(line!, style: small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The notice card under the plan: one reason, one button. [warn] tints it
/// orange for a problem.
class StatusCard extends StatelessWidget {
  final String title;
  final String body;
  final WispPose? wisp;
  final bool warn;
  final Widget? action;
  final VoidCallback? onClose;
  const StatusCard({
    super.key,
    required this.title,
    required this.body,
    this.wisp,
    this.warn = false,
    this.action,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final paper = theme.colorScheme.surface;
    final pop = theme.extension<Paper>()?.pop ?? t.highlight;
    final tint = warn
        ? Color.lerp(paper, const Color(0xFFFF9A4D), 0.24)!
        : Color.lerp(paper, pop, 0.35)!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: t.edge, width: 0.5),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [paper, paper, tint],
            stops: const [0, 0.3, 1],
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: onClose != null && wisp == null ? 28 : 0,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 18,
                                height: 1.25,
                                letterSpacing: -0.3,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(body, style: const TextStyle(fontSize: 16)),
                          ],
                        ),
                      ),
                    ),
                    if (wisp != null)
                      Padding(
                        padding: EdgeInsets.only(
                          left: 10,
                          right: onClose != null ? 26 : 0,
                        ),
                        // Wide poses (nap) shrink to fit instead of
                        // squeezing the text.
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 104),
                          child: WispPicture(wisp!, height: 104),
                        ),
                      ),
                  ],
                ),
                if (action != null) ...[const SizedBox(height: 14), action!],
              ],
            ),
            if (onClose != null)
              Positioned(
                right: -4,
                top: -4,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  tooltip: 'Close',
                  onPressed: onClose,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A one-line glass notice at the top of a page, such as "Purchase
/// cancelled". Screens 2.7, 3.6, 3.8, 3.12 and 4.5.
class BillingBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final bool error;
  final VoidCallback? onClose;
  const BillingBanner({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.error = false,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final red = theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Glass(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: [
            Icon(icon, size: 24, color: error ? red : t.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: error ? red : null,
                      height: 1.3,
                    ),
                  ),
                  if (body != null)
                    Text(
                      body!,
                      style: TextStyle(
                        fontSize: 15,
                        color: t.muted,
                        height: 1.35,
                      ),
                    ),
                ],
              ),
            ),
            if (onClose != null)
              IconButton(
                icon: Icon(Icons.close_rounded, color: t.muted),
                tooltip: 'Close',
                onPressed: onClose,
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

final termsUrl = Uri.parse('https://lazytax.club/legal/terms');
final privacyUrl = Uri.parse('https://lazytax.club/legal/privacy');

Future<void> openOutside(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Restore purchases, Terms of Use and Privacy Policy, under the buy button.
class LegalLinks extends StatelessWidget {
  final VoidCallback? onRestore;
  const LegalLinks({super.key, this.onRestore});

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    Widget link(String label, VoidCallback? onTap) => Semantics(
      link: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: t.muted,
                decoration: TextDecoration.underline,
                decorationColor: t.muted,
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        mainAxisAlignment: onRestore == null
            ? MainAxisAlignment.spaceEvenly
            : MainAxisAlignment.spaceBetween,
        children: [
          if (onRestore != null) link('Restore purchases', onRestore),
          link('Terms of Use', () => openOutside(termsUrl)),
          link('Privacy Policy', () => openOutside(privacyUrl)),
        ],
      ),
    );
  }
}

/// A full-width text action under a [PaperButton], such as Not now.
class BillingTextButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  /// Grey text instead of the accent.
  final bool muted;
  const BillingTextButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.muted = true,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: GlassTextButton(label: label, onPressed: onPressed, muted: muted),
  );
}

/// Signs out after asking, so the person can sign in to the LazyTax account
/// the store plan belongs to.
Future<void> switchAccount(BuildContext context) async {
  final ok = await showGlassConfirm(
    context,
    title: 'Switch account?',
    message: 'You will be signed out. Then sign in to the other account.',
    confirmLabel: 'Sign out',
    destructive: false,
  );
  if (!ok || !context.mounted) return;
  Navigator.of(context).popUntil((r) => r.isFirst);
  await context.read<AuthService>().signOut();
}
