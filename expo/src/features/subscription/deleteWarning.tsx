import { Text, View } from 'react-native';
import type { SessionController } from '../../session/controller';
import { usePaper } from '../../theme';
import { Glass, GlassPage, type Navigation, PaperButton, useNavigation, WispPicture } from '../../ui';
import { dayMonth } from './billingPages';
import { type SubscriptionController, subscriptionControllerFor } from './subscriptionController';
export async function confirmStorePlanBeforeDelete(nav: Navigation, session: SessionController) {
  const controller: SubscriptionController | null = subscriptionControllerFor(session);
  if (!controller) return true;
  try {
    await controller.loadStatus();
    if (!controller.status?.store || !controller.status.hasAccess) return true;
    return (await nav.open<boolean>('delete-warning', { controller })) ?? false;
  } finally {
    controller.dispose();
  }
}
export function DeleteWarningView({ controller: c }: { controller: SubscriptionController }) {
  const p = usePaper(),
    nav = useNavigation(),
    s = c.status;
  if (!s) return null;
  const store = c.company === 'Apple' ? 'App Store' : 'Google Play';
  const end = s.accessEndsAt ?? s.renewsAt;
  return (
    <GlassPage
      title="Delete account"
      modal
      dock={
        <View style={{ gap: 14 }}>
          {s.autoRenew && <PaperButton label={`Manage in ${store}`} external onPressed={() => c.manageStore()} />}
          <PaperButton label="Go back" kind="secondary" onPressed={() => nav.pop(false)} />
          <PaperButton label="Continue deletion" kind="danger" onPressed={() => nav.pop(true)} />
        </View>
      }
    >
      <View style={{ marginTop: 24, transform: [{ translateY: 6 }] }}>
        <WispPicture pose={s.autoRenew ? 'sit' : 'wave'} height={180} />
      </View>
      <Glass radius={28}>
        <View style={{ paddingHorizontal: 20, paddingVertical: 24 }}>
          <Text
            style={{
              fontSize: 23,
              lineHeight: 27.6,
              letterSpacing: -0.4,
              color: p.ink,
              textAlign: 'center',
              fontWeight: '700',
            }}
          >
            {s.autoRenew ? 'Cancel your plan first' : 'You won’t be charged again'}
          </Text>
          <Text
            style={{
              marginTop: 10,
              fontSize: 17,
              lineHeight: 24.3,
              letterSpacing: -0.1,
              color: p.muted,
              textAlign: 'center',
            }}
          >
            {s.autoRenew
              ? `Deleting LazyTax won’t cancel your ${store} subscription. You may still be charged.`
              : `Your plan is cancelled. It ends on ${end ? dayMonth(end) : 'its end date'}. If you delete now, you lose the days left.`}
          </Text>
        </View>
      </Glass>
    </GlassPage>
  );
}
