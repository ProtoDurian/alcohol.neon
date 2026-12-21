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
import '../../theme/app_theme.dart';
import '../../theme/appearance_setting.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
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

/// Profile: who you are, what you owe, the Appearance choice, and the places
/// Profile opens, grouped by what they do. The @username is the only name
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
    setState(() {
      _deleting = true;
      _deleteError = null;
    });

    final res = await session.users.deleteMe();
    if (!mounted) return;

    switch (res) {
      case Ok():
        // Account + Logto identity are gone server-side; clear the local session.
        // signOut() flips to unauthenticated up front (its network revocation is
        // best-effort and benign here — the identity is already purged), which
        // pops the navigator back to the signed-out shell and disposes this
        // screen. Deliberately not awaited so the confirmation never stalls
        // behind the network; the messenger is app-level and outlives this route.
        showGlassToast(context, 'Your account has been deleted.');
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

    return [
      if (user != null && !user.active)
        const GlassBanner(
          icon: Icons.block_rounded,
          title: 'Your account is inactive',
          error: true,
        ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Glass(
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
                    fontWeight: FontWeight.w700,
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
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (user?.emailVerified ?? false) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: t.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Verified',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: t.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      if (owed > 0)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Glass(
            child: GlassRow(
              leading: const IconTile(
                Icons.receipt_long_rounded,
                AppColors.fail,
              ),
              title: 'Owed',
              badgeLabel: 'You owe money',
              subtitle: 'Missed days and how they are charged',
              value: formatMoney(owed, currency),
              onTap: () => _push(const OwedView()),
            ),
          ),
        ),
      const _AppearanceChoice(),
      const _ColourChoice(),
      const _VisitRow(),
      GlassSection(
        title: 'Checking off',
        dividerIndent: 60,
        children: [
          GlassRow(
            leading: const IconTile(Icons.directions_run_rounded, stravaOrange),
            title: 'Strava',
            subtitle: 'Habits tick themselves off from your activities',
            onTap: () => _push(const StravaView()),
          ),
          GlassRow(
            leading: const IconTile(Icons.nfc_rounded, Color(0xFF6366F1)),
            title: 'NFC tags',
            subtitle: 'See which habit a tag ticks off',
            onTap: () => _push(const TagInspectorView()),
          ),
        ],
      ),
      GlassSection(
        title: 'Stakes',
        dividerIndent: 60,
        children: [
          GlassRow(
            leading: const IconTile(Icons.group_rounded, Color(0xFF0EA5E9)),
            title: 'Friends',
            subtitle: 'Who hears when you miss',
            onTap: () => _push(const FriendsView()),
          ),
          GlassRow(
            leading: const IconTile(Icons.favorite_rounded, Color(0xFFE11D48)),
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
        dividerIndent: 60,
        children: [
          GlassRow(
            leading: const IconTile(
              Icons.beach_access_rounded,
              AppColors.vacation,
            ),
            title: 'Vacations',
            subtitle: 'Pause every habit for a date range',
            onTap: () => _push(const VacationListView()),
          ),
        ],
      ),
      GlassSection(
        title: 'Account',
        dividerIndent: 60,
        children: [
          GlassRow(
            leading: const IconTile(Icons.settings_rounded, Color(0xFF71717A)),
            title: 'Settings',
            subtitle: 'Timezone, default charity and card',
            onTap: () => _push(const SettingsView()),
          ),
          GlassRow(
            leading: const IconTile(
              Icons.workspace_premium_rounded,
              Color(0xFFF59E0B),
            ),
            title: 'Plan',
            subtitle: 'See or change your plan',
            onTap: () => _push(const SubscriptionView()),
          ),
        ],
      ),
      GlassSection(
        children: [
          GlassRow(
            title: 'Sign out',
            centered: true,
            destructive: true,
            chevron: false,
            onTap: _deleting ? null : _signOut,
          ),
        ],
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

/// The @username on one line: the font shrinks from 22 to 14 px to fit, and
/// only then ends with "…". The copy icon beside it is 1em of that size and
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
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.22,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        // The largest size, 22 down to 14, at which the name, the gap and
        // the icon (0.36em + 1em) fit; below 14 the name ends with "…".
        var size = 22.0;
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
          final width = painter.width + (copyable ? em * 1.36 : 0);
          painter.dispose();
          if (width <= constraints.maxWidth) break;
        }
        final em = scaler.scale(size);
        return Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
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
                          height: 32,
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
                                  size: Size.square(em),
                                  painter: _CopyIconPainter(t.accent),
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

/// Colour, right under Appearance: a row with the current colour that opens
/// The visit streak (days in a row the app was opened). It opens the visit
/// sheet with the last 7 days and the best.
class _VisitRow extends StatelessWidget {
  const _VisitRow();

  @override
  Widget build(BuildContext context) {
    final visits = context.watch<VisitController?>();
    if (visits == null) return const SizedBox.shrink();
    final days = visitDays(visits.streak?.current ?? 0);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        button: true,
        label: 'Visit streak, $days',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.98,
          onTap: () => showVisitSheet(context),
          child: Glass(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 58),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    const Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: VisitLegend(size: 16),
                      ),
                    ),
                    Text(
                      days,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right_rounded, size: 20),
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

/// Sky (with its Paper look), Mint, Lake, Clay and Ink, each with a light and a dark sample. A tap
/// applies at once and is saved on this device; there's no Save.
class _ColourChoice extends StatefulWidget {
  const _ColourChoice();

  @override
  State<_ColourChoice> createState() => _ColourChoiceState();
}

class _ColourChoiceState extends State<_ColourChoice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    return ValueListenableBuilder<AppColour>(
      valueListenable: ColourSetting.instance,
      builder: (_, chosen, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          Semantics(
            button: true,
            expanded: _open,
            label: 'Colour, ${chosen.label}',
            excludeSemantics: true,
            child: Pressable(
              scale: 0.98,
              onTap: () => setState(() => _open = !_open),
              child: Glass(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 58),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: t.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Colour',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          chosen.label,
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          _open
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: t.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_open) ...[
            const SizedBox(height: 10),
            for (final c in AppColour.values) ...[
              _ColourOption(
                colour: c,
                selected: c == chosen,
                onTap: () => ColourSetting.instance.set(c),
              ),
              const SizedBox(height: 8),
            ],
            const GlassFooter('Applies immediately on this device.'),
          ],
        ],
      ),
    );
  }
}

/// One colour in the chooser: its light and dark samples, its name, and a
/// tick and accent outline when chosen.
class _ColourOption extends StatelessWidget {
  final AppColour colour;
  final bool selected;
  final VoidCallback onTap;
  const _ColourOption({
    required this.colour,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    Widget sample(Color base, Color dot) => Container(
      width: 34,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x22888888)),
      ),
      child: Container(
        width: 17,
        height: 17,
        decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
      ),
    );
    const radius = BorderRadius.all(Radius.circular(18));
    return Semantics(
      button: true,
      selected: selected,
      label: selected ? '${colour.label}, selected' : colour.label,
      excludeSemantics: true,
      child: Pressable(
        scale: 0.98,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Stack(
          children: [
            Glass(
              radius: radius,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 66),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      sample(
                        colour.paper?.light.background ??
                            const Color(0xFFF2F2F7),
                        colour.light,
                      ),
                      const SizedBox(width: 4),
                      sample(
                        colour.paper?.dark.background ??
                            const Color(0xFF0A0A0A),
                        colour.dark,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          colour.label,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(Icons.check_rounded, size: 20, color: t.accent),
                    ],
                  ),
                ),
              ),
            ),
            if (selected)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      border: Border.all(color: t.accent, width: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A titled glass pill of options, one selected, with a footer line.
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
              height: 36,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: on ? t.accent : Colors.transparent,
              ),
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: on ? t.onAccent : theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: t.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Glass(
          radius: const BorderRadius.all(Radius.circular(22)),
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [for (final e in options.entries) option(e.key, e.value)],
          ),
        ),
        GlassFooter(footer),
      ],
    );
  }
}
