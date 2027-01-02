import { useState } from 'react';
import { Text, View } from 'react-native';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import { GlassPage, GlassTextButton, type Navigation, PaperButton, useNavigation } from '../../ui';
import { openRestore, type PickerBanner, showBillingEnd } from './billingPages';
import { BillingBanner, BillingMessagePage, BillingTextButton, LegalLinks, useSwitchAccount } from './billingWidgets';
import { CompareCard, PlanCards, PlanPanel } from './planLooks';
import { type SubscriptionController, useSubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';
export async function openPlanPicker(
  nav: Navigation,
  controller: SubscriptionController,
  { why }: { why?: string | null } = {},
) {
  return (await nav.open<boolean>('plan-picker', { controller, why })) ?? false;
}
export async function openWebPlans(nav: Navigation, controller: SubscriptionController) {
  await nav.open('web-plans', { controller });
}
type Props = { controller: SubscriptionController };
const banners = {
  cancelled: ['Purchase cancelled', 'Your plan hasn’t changed.'],
  priceChanged: ['The price changed', 'Check it, then tap again.'],
  noAnswer: ['No purchase was confirmed', 'You can try again.'],
};
export function PlanPickerView({
  controller: c,
  why,
  banner,
  selected,
}: Props & { why?: string | null; banner?: PickerBanner; selected?: string }) {
  const p = usePaper(),
    nav = useNavigation(),
    session = useSession(),
    switchAccount = useSwitchAccount();
  useSubscriptionController(c);
  const [sel, setSel] = useState(selected ?? 'pro');
  const [notice, setNotice] = useState<PickerBanner>(banner ?? (c.status?.pendingExpired ? 'noAnswer' : 'none'));
  const email = session.auth.claims()?.email;
  if (c.loading)
    return <BillingMessagePage wisp="search" busy title="Checking your plan…" body="This only takes a moment." />;
  const paid = c.paidPlans,
    plan = paid.find(item => item.key === sel) ?? paid[0];
  const actions = c.actions;
  const web = actions.checkoutWeb && !actions.checkoutStore;
  const price = plan ? c.priceOf(plan) : null,
    dead = price == null && (c.pricesLoaded || web);
  const name = tierLabel(plan?.key ?? '');
  const store = c.ios ? 'App Store' : 'Google Play';
  async function buy() {
    if (!plan || c.busy || !actions.canBuy || !c.priceOf(plan)) return;
    const tier = plan.key ?? sel;
    const retry = () => c.buy(tier, { shownPrice: c.priceOf(plan) });
    const result = await showBillingEnd(nav, c, await retry(), { tier, retry });
    if (result === null) nav.pop(true);
    else setNotice(result);
  }
  const dock = plan && (
    <View>
      <Text style={{ marginBottom: 10, textAlign: 'center', color: p.ink, fontSize: 15, lineHeight: 21 }}>
        {dead ? (
          `We can’t show the ${name} price right now.`
        ) : (
          <>
            {name} costs <Text style={{ fontWeight: '700' }}>{price ?? '…'} a month</Text>. It renews each month until
            you cancel. {web ? 'Cancel in LazyTax billing.' : `Cancel in ${store} subscriptions.`}
          </>
        )}
      </Text>
      {dead && c.showStoreErrors && c.pricesError && (
        <Text style={{ marginTop: -6, marginBottom: 10, fontSize: 13, color: p.muted, textAlign: 'center' }}>
          {c.pricesError}
        </Text>
      )}
      {dead ? (
        <PaperButton label="Reload prices" onPressed={() => c.loadPrices()} />
      ) : (
        <PaperButton
          label={
            web
              ? c.busy
                ? 'Opening your browser…'
                : 'Continue on the web'
              : c.busy
                ? `Opening ${c.ios ? 'the App Store' : 'Google Play'}…`
                : `Subscribe to ${name}`
          }
          busy={c.busy}
          external={web && !c.busy}
          onPressed={price && actions.canBuy ? buy : undefined}
        />
      )}
      {web && !dead && (
        <Text style={{ marginTop: 6, textAlign: 'center', fontSize: 14, color: p.muted }}>Opens in your browser.</Text>
      )}
      <BillingTextButton label="Stay on Free" onPressed={() => nav.pop(false)} />
      <LegalLinks onRestore={() => openRestore(nav, c)} />
    </View>
  );
  return (
    <GlassPage title="Choose a plan" dock={dock}>
      {notice !== 'none' && (
        <BillingBanner title={banners[notice][0]} body={banners[notice][1]} onClose={() => setNotice('none')} />
      )}
      <PlanCards
        plans={paid}
        lit={plan?.key}
        lead="You can keep using Free."
        price={item => (c.pricesLoaded || web ? (c.priceOf(item) ?? '–') : null)}
        onSelect={setSel}
      />
      <CompareCard plans={[...c.plans.filter(item => item.priceCents === 0), ...paid]} lit={plan?.key} why={why} />
      {email && (
        <View style={{ flexDirection: 'row', alignItems: 'center', paddingLeft: 6, paddingVertical: 10 }}>
          <Text numberOfLines={1} style={{ flex: 1, fontSize: 14, color: p.muted }}>
            LazyTax account: {email}
          </Text>
          <GlassTextButton label="Switch" onPressed={switchAccount} />
        </View>
      )}
    </GlassPage>
  );
}
export function WebPlansView({ controller: c }: Props) {
  const p = usePaper(),
    nav = useNavigation(),
    mine = c.status?.planTier ?? c.status?.tier;
  return (
    <GlassPage title="Plans" footer={<LegalLinks onRestore={() => openRestore(nav, c)} />}>
      <PlanCards plans={c.paidPlans} lit={mine} mine={mine} />
      <CompareCard plans={c.plans} lit={mine} />
      <View style={{ height: 14 }} />
      <PlanPanel style={{ paddingHorizontal: 16, paddingVertical: 14 }}>
        <Text style={{ fontWeight: '700', fontSize: 17, color: p.ink }}>You subscribed on the web</Text>
        <Text style={{ fontSize: 16, color: p.ink }}>
          You can’t change plan here. Want another one? Cancel first. When {tierLabel(mine ?? '')} ends, you can pick a
          new plan here.
        </Text>
      </PlanPanel>
    </GlassPage>
  );
}
