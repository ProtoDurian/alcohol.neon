import 'dart:async';

import 'package:flutter/material.dart';

import '../../generated/zinc/models/plan_res.dart';
import '../../widgets/paper_button.dart';
import 'billing_widgets.dart';
import 'plan_perks.dart';
import 'subscription_controller.dart';
import 'tier.dart';

final supportUrl = Uri.parse('mailto:support@lazytax.club');

/// "22 January 2027".
String longDate(DateTime d) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final l = d.toLocal();
  return '${l.day} ${months[l.month - 1]} ${l.year}';
}

/// "22 January".
String dayMonth(DateTime d) {
  final parts = longDate(d).split(' ');
  return '${parts[0]} ${parts[1]}';
}

/// A banner the picker shows after a purchase came back without a plan.
enum PickerBanner { none, cancelled, priceChanged, noAnswer }

/// Shows the screen for how a purchase of [tier] ended and returns what the
/// picker should show when the person comes back. Returns null when the plan
/// changed: the picker then closes.
Future<PickerBanner?> showBillingEnd(
  BuildContext context,
  SubscriptionController c,
  BillingEnd end, {
  required String tier,
  required Future<BillingEnd> Function() retry,
}) async {
  final nav = Navigator.of(context);
  Future<T?> push<T>(Widget page) =>
      nav.push<T>(MaterialPageRoute(builder: (_) => page));
  switch (end) {
    case BillingEnd.confirmed:
      await push<void>(SuccessPage(controller: c, tier: tier));
      return null;
    case BillingEnd.checking:
      final ok = await push<bool>(CheckingPurchasePage(controller: c));
      if (ok == true && context.mounted) {
        await push<void>(SuccessPage(controller: c, tier: tier));
        return null;
      }
      return PickerBanner.none;
    case BillingEnd.cancelled:
      return PickerBanner.cancelled;
    case BillingEnd.priceChanged:
      return PickerBanner.priceChanged;
    case BillingEnd.pending:
      final ok = await push<bool>(
        StatusCheckPage(
          controller: c,
          wisp: WispPose.nap,
          title: c.ios ? 'Waiting for approval' : 'Payment pending',
          body: c.ios
              ? 'A parent needs to say yes in Ask to Buy. You keep Free until '
                    'then.'
              : 'Follow the steps in Google Play to finish. You keep Free '
                    'until then.',
          secondLabel: 'Done',
        ),
      );
      if (ok == true && context.mounted) {
        await push<void>(SuccessPage(controller: c, tier: tier));
        return null;
      }
      return PickerBanner.none;
    case BillingEnd.webOpened:
      final ok = await push<bool>(
        StatusCheckPage(
          controller: c,
          wisp: WispPose.sit,
          title: 'Finish in your browser',
          body: 'Come back here when you are done. We will check for you.',
          secondLabel: 'Open the page again',
          secondAccent: true,
          onSecond: () => c.buy(tier),
        ),
      );
      if (ok == true && context.mounted) {
        await push<void>(SuccessPage(controller: c, tier: tier));
        return null;
      }
      return PickerBanner.none;
    case BillingEnd.unsure:
      final ok = await push<bool>(
        StatusCheckPage(
          controller: c,
          wisp: WispPose.search,
          title: 'Don’t pay again',
          body: 'We’re still checking your payment. You may have paid already.',
          secondLabel: 'Get help',
          secondAccent: true,
          onSecond: () => openOutside(supportUrl),
        ),
      );
      if (ok == true && context.mounted) {
        await push<void>(SuccessPage(controller: c, tier: tier));
        return null;
      }
      return PickerBanner.none;
    case BillingEnd.otherAccount:
      await push<void>(OtherAccountPage(controller: c));
      return PickerBanner.none;
    case BillingEnd.conflict:
      // The Subscription page shows "We found another payment".
      await c.load();
      return null;
    case BillingEnd.failed ||
        BillingEnd.unavailable ||
        BillingEnd.checkFailed ||
        BillingEnd.nothingFound ||
        BillingEnd.noOwner:
      final again = await push<bool>(
        BillingMessagePage(
          wisp: WispPose.puzzled,
          title: 'Payment failed',
          body:
              'Your plan hasn’t changed. Check your payment method, then try '
              'again.',
          actions: [
            Builder(
              builder: (ctx) => PaperButton(
                label: 'Try again',
                onPressed: () => Navigator.pop(ctx, true),
              ),
            ),
            Builder(
              builder: (ctx) => BillingTextButton(
                'Not now',
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      );
      if (again != true || !context.mounted) return PickerBanner.none;
      final next = await retry();
      if (!context.mounted) return PickerBanner.none;
      return showBillingEnd(context, c, next, tier: tier, retry: retry);
  }
}

/// "You're on Pro!" once zinc confirms the plan. Screens 3.5 and 9.2.
class SuccessPage extends StatelessWidget {
  final SubscriptionController controller;
  final String tier;

  /// Restore: "Pro is back!" or "Pro is already active".
  final bool restored;
  const SuccessPage({
    super.key,
    required this.controller,
    required this.tier,
    this.restored = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.status;
    final name = tierLabel(s?.tier ?? tier);
    final booked = s?.nextTier == tier && s?.tier != tier;
    final title = booked
        ? '${tierLabel(tier)} starts on ${dayMonth(s!.renewsAt ?? s.accessEndsAt ?? DateTime.now())}'
        : restored
        ? (c.restoredWasActive ? '$name is already active' : '$name is back!')
        : 'You’re on $name!';
    final renews = s?.renewsAt;
    final PlanRes? plan = c.planFor(s?.tier ?? tier);
    return BillingMessagePage(
      wisp: WispPose.cheer,
      happy: true,
      back: false,
      title: title,
      body: renews == null ? 'Thank you.' : 'Renews on ${longDate(renews)}.',
      ticks: restored || plan == null ? const [] : planPerks(plan),
      actions: [
        PaperButton(label: 'Done', onPressed: () => Navigator.pop(context)),
      ],
    );
  }
}

/// "Checking your purchase…": asks zinc again every few seconds until the
/// plan shows up. Pops true then. Screen 3.4.
class CheckingPurchasePage extends StatefulWidget {
  final SubscriptionController controller;
  const CheckingPurchasePage({super.key, required this.controller});

  @override
  State<CheckingPurchasePage> createState() => _CheckingPurchasePageState();
}

class _CheckingPurchasePageState extends State<CheckingPurchasePage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  Future<void> _check() async {
    if (await widget.controller.checkStatus() && mounted) {
      _timer?.cancel();
      Navigator.pop(context, true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    child: BillingMessagePage(
      wisp: WispPose.search,
      back: false,
      busy: true,
      title: 'Checking your purchase…',
      body: 'You can leave this screen. We will keep checking.',
      actions: [
        BillingTextButton('Leave', onPressed: () => Navigator.pop(context)),
      ],
    ),
  );
}

/// A wait with Check status: Ask to Buy, a pending Google payment, web
/// checkout in the browser, or "Don't pay again". Pops true once zinc shows
/// a paid plan. Screens 3.3, 3.7, 3.9 and 3.11.
class StatusCheckPage extends StatefulWidget {
  final SubscriptionController controller;
  final WispPose wisp;
  final String title;
  final String body;
  final String secondLabel;

  /// The second action in the accent colour instead of grey.
  final bool secondAccent;

  /// The second action; closes the page when null.
  final FutureOr<void> Function()? onSecond;
  const StatusCheckPage({
    super.key,
    required this.controller,
    required this.wisp,
    required this.title,
    required this.body,
    required this.secondLabel,
    this.secondAccent = false,
    this.onSecond,
  });

  @override
  State<StatusCheckPage> createState() => _StatusCheckPageState();
}

class _StatusCheckPageState extends State<StatusCheckPage>
    with WidgetsBindingObserver {
  bool _checking = false;
  bool _notYet = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the browser: check for the person.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final ok = await widget.controller.checkStatus();
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _checking = false;
      _notYet = true;
    });
  }

  @override
  Widget build(BuildContext context) => BillingMessagePage(
    wisp: widget.wisp,
    title: widget.title,
    body: widget.body,
    note: _notYet ? 'Nothing yet. Check again in a moment.' : null,
    actions: [
      PaperButton(label: 'Check status', busy: _checking, onPressed: _check),
      BillingTextButton(
        widget.secondLabel,
        muted: !widget.secondAccent,
        onPressed: () async {
          final second = widget.onSecond;
          if (second == null) {
            Navigator.pop(context);
          } else {
            await second();
          }
        },
      ),
    ],
  );
}

/// The store account pays for another LazyTax account. Screen 9.4.
class OtherAccountPage extends StatelessWidget {
  final SubscriptionController controller;
  const OtherAccountPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => BillingMessagePage(
    wisp: WispPose.puzzled,
    title: 'This plan is on another account',
    body:
        'Your ${controller.ios ? 'Apple' : 'Google'} account already pays for '
        'another LazyTax account. Sign in to that one.',
    note: 'You haven’t been charged.',
    actions: [
      PaperButton(
        label: 'Switch account',
        onPressed: () => switchAccount(context),
      ),
      BillingTextButton(
        'Get help',
        muted: false,
        onPressed: () => openOutside(supportUrl),
      ),
    ],
  );
}

/// Opens Restore purchases (section 9).
Future<void> openRestore(BuildContext context, SubscriptionController c) =>
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => RestorePage(controller: c)));

/// Restore purchases: "Checking past purchases…", then what it found.
/// Screens 9.1 to 9.6. Runs only after a tap, and never charges.
class RestorePage extends StatefulWidget {
  final SubscriptionController controller;
  const RestorePage({super.key, required this.controller});

  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  BillingEnd? _end;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _end = null);
    final end = await widget.controller.restore();
    if (mounted) setState(() => _end = end);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    Widget close(String label) =>
        BillingTextButton(label, onPressed: () => Navigator.pop(context));
    final help = BillingTextButton(
      'Get help',
      muted: false,
      onPressed: () => openOutside(supportUrl),
    );
    final tryAgain = PaperButton(label: 'Try again', onPressed: _run);
    return switch (_end) {
      null => const BillingMessagePage(
        wisp: WispPose.search,
        back: false,
        busy: true,
        title: 'Checking past purchases…',
        body: 'You won’t be charged.',
      ),
      BillingEnd.confirmed => SuccessPage(
        controller: c,
        tier: c.status?.tier ?? 'pro',
        restored: true,
      ),
      BillingEnd.otherAccount => OtherAccountPage(controller: c),
      BillingEnd.nothingFound => BillingMessagePage(
        wisp: WispPose.puzzled,
        title: 'No active purchase found',
        body:
            'Check that you use the ${c.ios ? 'Apple' : 'Google'} account you '
            'paid with.',
        actions: [tryAgain, help],
      ),
      BillingEnd.noOwner => BillingMessagePage(
        wisp: WispPose.search,
        title: 'We couldn’t match this purchase',
        body: 'Please don’t buy again. We can sort it out.',
        actions: [
          PaperButton(
            label: 'Get help',
            onPressed: () => openOutside(supportUrl),
          ),
          close('Not now'),
        ],
      ),
      _ => BillingMessagePage(
        wisp: WispPose.puzzled,
        title: 'We couldn’t check',
        body: 'Your purchases are safe. Try again in a moment.',
        actions: [tryAgain, close('Not now')],
      ),
    };
  }
}
