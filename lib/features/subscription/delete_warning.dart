import 'package:flutter/material.dart';

import '../../theme/glass.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_widgets.dart';
import 'subscription_controller.dart';
import 'subscription_view.dart';

/// Before "Delete account?": deleting LazyTax doesn't cancel an App Store or
/// Google Play subscription, so a store plan gets its own warning first.
/// True when deletion may go on. Screens 10.1 and 10.2.
Future<bool> confirmStorePlanBeforeDelete(BuildContext context) async {
  final c = subscriptionControllerFor(context);
  if (c == null) return true;
  try {
    await c.loadStatus();
    final s = c.status;
    if (!context.mounted) return false;
    if (s == null || !s.store || !s.hasAccess) return true;
    return await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => DeleteWarningView(controller: c),
          ),
        ) ??
        false;
  } finally {
    c.dispose();
  }
}

class DeleteWarningView extends StatelessWidget {
  final SubscriptionController controller;
  const DeleteWarningView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.status!;
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final renews = s.autoRenew;
    final store = c.company == 'Apple' ? 'App Store' : 'Google Play';
    final end = s.accessEndsAt ?? s.renewsAt;
    return GlassPage(
      title: 'Delete account',
      modal: true,
      dock: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (renews) ...[
            PaperButton(
              label: 'Manage in $store',
              external: true,
              onPressed: c.manageStore,
            ),
            const SizedBox(height: 14),
          ],
          PaperButton(
            label: 'Go back',
            kind: PaperButtonKind.secondary,
            onPressed: () => Navigator.pop(context, false),
          ),
          const SizedBox(height: 14),
          PaperButton(
            label: 'Continue deletion',
            kind: PaperButtonKind.danger,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
      children: [
        const SizedBox(height: 24),
        Transform.translate(
          offset: const Offset(0, 6),
          child: WispPicture(
            renews ? WispPose.sit : WispPose.wave,
            height: 180,
          ),
        ),
        Glass(
          radius: const BorderRadius.all(Radius.circular(28)),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            children: [
              Text(
                renews
                    ? 'Cancel your plan first'
                    : 'You won’t be charged again',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                renews
                    ? 'Deleting LazyTax won’t cancel your $store subscription. '
                          'You may still be charged.'
                    : 'Your plan is cancelled. It ends on '
                          '${end == null ? 'its end date' : dayMonth(end)}. '
                          'If you delete now, you lose the days left.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, color: t.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
