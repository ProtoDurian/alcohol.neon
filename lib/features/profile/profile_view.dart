import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/app_loader.dart';

import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../dev/dev_config_view.dart';
import '../../core/problem.dart';
import '../../generated/zinc/models/user_principal_res.dart';
import '../../session/session_controller.dart';
import '../../theme/appearance_setting.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../theme/raised_paper.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../charity/charity_picker.dart';
import '../dashboard/dashboard_controller.dart';
import '../dashboard/owed.dart';
import '../dashboard/owed_view.dart';
import '../friends/friends_view.dart';
import '../nfc/tag_inspector_view.dart';
import '../settings/settings_view.dart';
import '../strava/strava_view.dart';
import '../subscription/subscription_view.dart';
import '../vacation/vacation_list_view.dart';
import '../visit/visit_card.dart';
import '../visit/visit_controller.dart';
import '../visit/visit_sheet.dart';
import '../subscription/delete_warning.dart';

/// Profile: who you are and what you owe, the visit streak, the places
/// Profile opens grouped by what they do, then Appearance, each on a raised
/// paper card. The @username is the only name
/// shown, with the email under it; username, verified and active come from
/// `GET /User/Me/All`. Seven taps on the name open the developer menu (which
/// also has "Send test notification").
class ProfileView extends StatefulWidget {
  /// Shown as a home tab, so with no back button.
  final bool tab;
  const ProfileView({super.key, this.tab = false});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  UserClaims? _claims;
  UserPrincipalRes? _user;
  bool _loading = true;
  Problem? _error;

  // Account-deletion action state (separate from the page-load _error above).
  bool _deleting = false;
  Problem? _deleteError;

  // Secret dev-menu entry: 7 taps on the name, then the dev password.
  int _nameTaps = 0;
  Timer? _tapReset;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tapReset?.cancel();
    super.dispose();
  }

  void _onNameTap() {
    _tapReset?.cancel();
    _tapReset = Timer(const Duration(seconds: 2), () => _nameTaps = 0);
    if (++_nameTaps >= 7) {
      _nameTaps = 0;
      _tapReset?.cancel();
      openDevConfig(context);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<AuthService>();
    final session = context.read<SessionController>();

    final claims = await auth.claims();
    final meRes = await session.users.me();
    if (!mounted) return;

    switch (meRes) {
      case Ok(:final value):
        setState(() {
          _claims = claims;
          _user = value.principal;
          _loading = false;
        });
      case Err(:final problem):
        setState(() {
          _claims = claims;
          _loading = false;
          _error = problem;
        });
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  // AuthService is a ChangeNotifier and RootView reacts to its status — just sign
  // out and let the shell swap to the signed-out experience (no manual nav).
  void _signOut() => context.read<AuthService>().signOut();

  /// Permanently deletes the account after an explicit irreversible confirmation.
  /// On success we sign out — RootView reacts to the status change and swaps to the
  /// signed-in/locked-out shell. A 409 means deletion is blocked by outstanding debt;
  /// we surface the server's message inline rather than a raw error.
  Future<void> _deleteAccount() async {
    if (!await confirmStorePlanBeforeDelete(context) || !mounted) return;
    final confirmed = await showGlassConfirm(
      context,
      title: 'Delete account?',
      message:
          'This permanently deletes your account and sign-in: your profile, '
          'habits, history, vacations, freeze balances, payment details and '
          'settings. It can’t be undone.\n\nPast charity-donation records are '
          'kept for accounting, with your personal details removed.',
      confirmLabel: 'Delete account',
    );
    if (!confirmed || !mounted) return;

    final session = context.read<SessionController>();
    final auth = context.read<AuthService>();
    final uid = session.userId;

    // Zinc needs Apple's permission to disconnect Apple. For a user who
    // signed in with Apple here but whose token zinc lacks, ask Apple once
    // now. Deletion never waits on Apple: any doubt skips the question.
    String? appleCode;
    final iPhone = Theme.of(context).platform == TargetPlatform.iOS;
    final askApple =
        iPhone &&
        uid != null &&
        await auth.nativeStore.signedInWithApple(uid) &&
        switch (await session.users.hasAppleToken()) {
          Ok(:final value) => !value,
          Err() => false,
        };
    if (askApple) {
      appleCode = await auth.confirmApple();
      if (!mounted) return;
      if (appleCode == null) {
        final anyway = await showGlassConfirm(
          context,
          title: 'Apple unavailable',
          message:
              'You can still delete your LazyTax account. We can’t '
              'disconnect Apple without confirmation.',
          confirmLabel: 'Delete anyway',
        );
        if (!anyway || !mounted) return;
      }
    }

    setState(() {
      _deleting = true;
      _deleteError = null;
    });

    final res = await session.users.deleteMe(appleCode: appleCode);
    if (!mounted) return;

    switch (res) {
      case Ok():
        // Account + Logto identity are gone server-side; clear the local session.
        // signOut() flips to unauthenticated up front (its network revocation is
        // best-effort and benign here — the identity is already purged), which
        // pops the navigator back to the signed-out shell and disposes this
        // screen. Deliberately not awaited so the confirmation never stalls
        // behind the network. With social sign-in, the sign-in screen shows
        // the notice under its buttons.
        if (auth.config.socialSignIn) {
          auth.signedOutNotice = 'Account deleted.';
        } else {
          // The messenger is app-level and outlives this route.
          showGlassToast(context, 'Account deleted.');
        }
        auth.signOut();
      case Err(:final problem):
        setState(() {
          _deleting = false;
          _deleteError = problem;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const GlassLoadingScreen();
    }
    return GlassPage(
      title: 'Profile',
      tab: widget.tab,
      children: _error != null
          ? [
              GlassBanner(
                icon: Icons.error_outline_rounded,
                title: _error!.title,
                body: _error!.detail,
                error: true,
                action: GlassTextButton(label: 'Retry', onPressed: _load),
              ),
            ]
          : _content(context),
    );
  }

  List<Widget> _content(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final user = _user;
    final username = user?.username?.trim() ?? '';
    final email = _claims?.email ?? user?.email ?? '';
    final handle = username.isNotEmpty ? username : email.trim();
    final initial = handle.isEmpty ? 'U' : handle[0].toUpperCase();
    final session = context.read<SessionController>();
    // What Today's overview says is owed; absent when Profile is opened
    // outside the home tabs.
    final dashboard = context.watch<DashboardController?>();
    final owed = parseMoney(dashboard?.totalDebt);
    final currency = dashboard == null || dashboard.habits.isEmpty
        ? null
        : dashboard.habits.first.stake.currency;

    final paper = theme.extension<Paper>();
    final link = paper?.link ?? t.accent;

    return [
      if (user != null && !user.active)
        const GlassBanner(
          icon: Icons.block_rounded,
          title: 'Your account is inactive',
          error: true,
        ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: PaperCard(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: t.accent,
                      child: Text(
                        initial,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: t.onAccent,
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _UsernameLine(
                            username: username,
                            fallback: email.isEmpty ? 'User' : email,
                            onNameTap: _onNameTap,
                          ),
                          if (email.isNotEmpty)
                            Text(
                              email,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: t.muted,
                                fontSize: 14,
                                height: 1.4,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          if (user?.emailVerified ?? false)
                            Text(
                              '✓ Verified',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: link,
                                fontSize: 14,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (owed > 0) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 58, right: 16),
                  child: Divider(height: 1, thickness: 1, color: t.separator),
                ),
                PaperRows(
                  child: GlassRow(
                    leading: const PaperTile(
                      Icons.receipt_long_rounded,
                      PaperTint.rose,
                    ),
                    title: 'Owed',
                    subtitle: 'Missed days and how they are charged',
                    value: formatMoney(owed, currency),
                    valueOwed: true,
                    onTap: () => _push(const OwedView()),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const _VisitRow(),
      GlassSection(
        title: 'Checking off',
        raised: true,
        children: [
          GlassRow(
            leading: const PaperTile(
              Icons.directions_run_rounded,
              PaperTint.strava,
            ),
            title: 'Strava',
            subtitle: 'Habits tick themselves off from your activities',
            onTap: () => _push(const StravaView()),
          ),
          GlassRow(
            leading: const PaperTile(Icons.nfc_rounded, PaperTint.sky),
            title: 'NFC tags',
            subtitle: 'See which habit a tag ticks off',
            onTap: () => _push(const TagInspectorView()),
          ),
        ],
      ),
      GlassSection(
        title: 'Stakes',
        raised: true,
        children: [
          GlassRow(
            leading: const PaperTile(Icons.group_rounded, PaperTint.sky),
            title: 'Friends',
            subtitle: 'Who hears when you miss',
            onTap: () => _push(const FriendsView()),
          ),
          GlassRow(
            leading: const PaperTile(Icons.favorite_rounded, PaperTint.rose),
            title: 'Charities',
            subtitle: 'Where money stakes go',
            onTap: () => _push(
              CharityBrowse(
                repository: session.charities,
                causeRepository: session.causes,
                selectionMode: false,
              ),
            ),
          ),
        ],
      ),
      GlassSection(
        title: 'Breaks',
        raised: true,
        children: [
          GlassRow(
            leading: const PaperTile(
              Icons.beach_access_rounded,
              PaperTint.amber,
            ),
            title: 'Vacations',
            subtitle: 'Pause every habit for a date range',
            onTap: () => _push(const VacationListView()),
          ),
        ],
      ),
      GlassSection(
        title: 'Account',
        raised: true,
        children: [
          GlassRow(
            leading: const PaperTile(Icons.settings_rounded, PaperTint.sand),
            title: 'Settings',
            subtitle: 'Timezone and card',
            onTap: () => _push(const SettingsView()),
          ),
          GlassRow(
            leading: const PaperTile(
              Icons.workspace_premium_rounded,
              PaperTint.amber,
            ),
            title: 'Plan',
            subtitle: 'See or change your plan',
            onTap: () => _push(const SubscriptionView()),
          ),
        ],
      ),
      const _AppearanceChoice(),
      const SizedBox(height: 24),
      PaperButton(
        label: 'Sign out',
        kind: PaperButtonKind.danger,
        onPressed: _deleting ? null : _signOut,
      ),
      if (_deleteError != null)
        GlassBanner(
          icon: Icons.error_outline_rounded,
          title:
              _deleteError!.status == 409 &&
                  (_deleteError!.detail?.trim().isEmpty ?? true)
              ? 'You have an outstanding debt. Please settle it before '
                    'deleting your account.'
              : _deleteError!.displayMessage,
          error: true,
        ),
      const SizedBox(height: 8),
      Center(
        child: GlassTextButton(
          label: _deleting ? 'Deleting…' : 'Delete account',
          destructive: true,
          onPressed: _deleting ? null : _deleteAccount,
        ),
      ),
    ];
  }
}

/// The @username on one line: the font shrinks from 20 to 14 px to fit, and
/// only then ends with "…". The muted copy icon beside it is 0.8em and
/// copies the full username (without the @, which friend search doesn't
/// take), then shows "Copied" above itself for a moment.
class _UsernameLine extends StatefulWidget {
  const _UsernameLine({
    required this.username,
    required this.fallback,
    required this.onNameTap,
  });

  /// Empty when zinc has no username yet; [fallback] shows instead.
  final String username;
  final String fallback;
  final VoidCallback onNameTap;

  @override
  State<_UsernameLine> createState() => _UsernameLineState();
}

class _UsernameLineState extends State<_UsernameLine> {
  final _iconLink = LayerLink();
  final _copied = OverlayPortalController();
  Timer? _hideCopied;

  @override
  void dispose() {
    _hideCopied?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.username));
    if (!mounted) return;
    _hideCopied?.cancel();
    _copied.show();
    _hideCopied = Timer(const Duration(milliseconds: 2200), _copied.hide);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final copyable = widget.username.isNotEmpty;
    final name = copyable ? '@${widget.username}' : widget.fallback;
    final base = (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
      height: 1.3,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // The largest size, 20 down to 14, at which the name, the gap and
        // the icon (0.36em + 0.8em) fit; below 14 the name ends with "…".
        var size = 20.0;
        for (; size > 14; size--) {
          final em = scaler.scale(size);
          final painter = TextPainter(
            text: TextSpan(
              text: name,
              style: base.copyWith(fontSize: size),
            ),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width = painter.width + (copyable ? em * 1.16 : 0);
          painter.dispose();
          if (width <= constraints.maxWidth) break;
        }
        final em = scaler.scale(size);
        return Padding(
          padding: EdgeInsets.zero,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 28),
            child: Row(
              children: [
                Flexible(
                  child: GestureDetector(
                    onTap: widget.onNameTap,
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      name,
                      style: base.copyWith(fontSize: size),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (copyable)
                  Semantics(
                    button: true,
                    label: 'Copy username',
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: _copy,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        // The gap before the icon and the line's height
                        // take taps too, so the target isn't just 1em.
                        padding: EdgeInsets.only(left: em * 0.36),
                        child: SizedBox(
                          height: 28,
                          child: Center(
                            child: OverlayPortal(
                              controller: _copied,
                              overlayChildBuilder: (_) => _CopiedPill(
                                link: _iconLink,
                                color: t.accent,
                                textColor: t.onAccent,
                              ),
                              child: CompositedTransformTarget(
                                link: _iconLink,
                                child: CustomPaint(
                                  size: Size.square(em * 0.8),
                                  painter: _CopyIconPainter(t.muted),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// "Copied", in an accent pill 5 px above the copy icon and 8 px past its
/// right edge. Drawn in the overlay so the profile card doesn't clip it.
class _CopiedPill extends StatelessWidget {
  const _CopiedPill({
    required this.link,
    required this.color,
    required this.textColor,
  });

  final LayerLink link;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: CompositedTransformFollower(
      link: link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.topRight,
      followerAnchor: Alignment.bottomRight,
      offset: const Offset(8, -5),
      child: Semantics(
        liveRegion: true,
        child: Container(
          height: 25,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: color,
          ),
          // widthFactor 1: the pill is as wide as its text, not the screen.
          child: Center(
            widthFactor: 1,
            child: Text(
              'Copied',
              style: TextStyle(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Two overlapping rounded squares, the mockup's copy icon, drawn on a
/// 24-unit grid with a 2-unit stroke so it scales with the name.
class _CopyIconPainter extends CustomPainter {
  const _CopyIconPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * u
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
      RRect.fromLTRBR(8 * u, 8 * u, 21 * u, 21 * u, Radius.circular(3 * u)),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(4 * u, 16 * u)
        ..quadraticBezierTo(3 * u, 16 * u, 3 * u, 14 * u)
        ..lineTo(3 * u, 5 * u)
        ..quadraticBezierTo(3 * u, 3 * u, 5 * u, 3 * u)
        ..lineTo(14 * u, 3 * u)
        ..quadraticBezierTo(16 * u, 3 * u, 16 * u, 5 * u),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CopyIconPainter old) => old.color != color;
}

/// System, Light or Dark for the app, applied at once and saved on this
/// device. The OS draws widgets, Live Activities and the launch screen, so
/// those keep following the phone; the footer says so.
class _AppearanceChoice extends StatelessWidget {
  const _AppearanceChoice();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppearanceSetting.instance,
      builder: (_, mode, _) => _SegmentedChoice<ThemeMode>(
        title: 'Appearance',
        selected: mode,
        options: const {
          ThemeMode.system: 'System',
          ThemeMode.light: 'Light',
          ThemeMode.dark: 'Dark',
        },
        onSelected: AppearanceSetting.instance.set,
        footer:
            '${mode == ThemeMode.system ? 'Follows your phone’s setting. ' : ''}'
            'Widgets, Live Activities and the launch screen always follow '
            'your phone.',
      ),
    );
  }
}

/// The visit streak (days in a row the app was opened) on a raised paper
/// card with Wisp, tinted like Today's visit card. It opens the visit sheet
/// with the last 7 days and the best.
class _VisitRow extends StatelessWidget {
  const _VisitRow();

  @override
  Widget build(BuildContext context) {
    final visits = context.watch<VisitController?>();
    if (visits == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final paper = theme.extension<Paper>();
    final glass = paper?.glass ?? t.strongFill;
    final pop = paper?.pop ?? t.accent;
    final link = paper?.link ?? t.accent;
    final days = visitDays(visits.streak?.current ?? 0);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        button: true,
        label: 'Visit streak, $days',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.98,
          onTap: () => showVisitSheet(context),
          child: PaperCard(
            gradient: LinearGradient(
              begin: const Alignment(-0.9, -1),
              end: const Alignment(0.9, 1),
              stops: const [0.3, 1],
              colors: [glass, Color.lerp(glass, pop, 0.27)!],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 110),
                child: Stack(
                  children: [
                    const Positioned(
                      right: 34,
                      bottom: 4,
                      width: 92,
                      height: 98,
                      child: Image(image: visitWisp, fit: BoxFit.contain),
                    ),
                    if (isCupertino(context))
                      Positioned(
                        right: 14,
                        top: 45,
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: t.muted.withValues(alpha: 0.75),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 130, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Visit streak',
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: link,
                            ),
                          ),
                          const SizedBox(height: 10),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  days,
                                  style: const TextStyle(
                                    fontSize: 32,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Icon(
                                  Icons.verified_rounded,
                                  size: 29,
                                  color: t.accent,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A titled paper switch of options, one selected, with a footer line: the
/// selected option is raised paper on a sunken track.
class _SegmentedChoice<T> extends StatelessWidget {
  const _SegmentedChoice({
    required this.title,
    required this.selected,
    required this.options,
    required this.onSelected,
    required this.footer,
  });

  final String title;
  final T selected;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;
  final String footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final dark = theme.brightness == Brightness.dark;
    final paper = theme.extension<Paper>();
    final selectedFill = dark
        ? const Color(0xFF5E5E78)
        : paper?.glass ?? t.strongFill;
    Widget option(T value, String label) {
      final on = selected == value;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: Pressable(
            onTap: () => onSelected(value),
            child: AnimatedContainer(
              duration: GlassMotion.of(context, GlassMotion.fast),
              curve: GlassMotion.curve,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: on ? selectedFill : Colors.transparent,
                boxShadow: on
                    ? const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 3,
                          offset: Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontSize: 15,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassHeading(title, link: true),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            color: dark ? const Color(0x47000000) : t.track,
          ),
          child: Row(
            children: [for (final e in options.entries) option(e.key, e.value)],
          ),
        ),
        GlassFooter(footer, large: true),
      ],
    );
  }
}
