import { type ReactNode, useEffect } from 'react';
import { AppState, Text, View } from 'react-native';
import { usePaper } from '../../theme';
import {
  ErrorCard,
  ErrorPage,
  GlassPage,
  GlassRow,
  GlassSection,
  PaperButton,
  useNavigation,
  useSheets,
} from '../../ui';
import { dayMonth, longDate, openRestore, supportUrl } from './billingPages';
import type { BillingActions, BillingStatus, PlanNotice } from './billingStatus';
import { BillingBanner, BillingMessagePage, LegalLinks, openOutside, StatusCard } from './billingWidgets';
import { openChangePlan } from './changePlanView';
import { freezePerk, isStarterWeekly } from './freezePolicy';
import { openKeepHabits } from './keepHabitsView';
import { PlanNote } from './planLooks';
import { hasStrava, planPerks } from './planPerks';
import { openPlanPicker, openWebPlans } from './planPickerView';
import { type SubscriptionController, useSubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';

export { subscriptionControllerFor } from './subscriptionController';

type Props = { c: SubscriptionController; s: BillingStatus; notice: PlanNotice };
function Notice({ c, s, notice }: Props) {
  const nav = useNavigation();
  const name = tierLabel(s.planTier ?? s.tier),
    until = s.accessEndsAt ?? s.renewsAt,
    day = until ? dayMonth(until) : '';
  const update = (
    <PaperButton
      label="Update payment method"
      external
      onPressed={() => (s.store ? c.manageStore() : c.openPortal())}
    />
  );
  const help = (secondary = false) => (
    <PaperButton
      label="Get help"
      kind={secondary ? 'secondary' : 'primary'}
      onPressed={() => openOutside(supportUrl)}
    />
  );
  const manage = <PaperButton label="Manage in Google Play" external onPressed={() => c.manageStore()} />;
  if (c.recovered && notice === 'none')
    return <StatusCard title="Payment received" body={`${name} is active again.`} />;
  if (s.waiting)
    return (
      <StatusCard
        title={c.ios ? 'Waiting for approval' : 'Payment pending'}
        body={c.ios ? 'A parent needs to say yes in Ask to Buy.' : 'Follow the steps in Google Play to finish.'}
        action={<PaperButton label="Check status" kind="secondary" busy={c.busy} onPressed={() => c.checkStatus()} />}
      />
    );
  switch (notice) {
    case 'none':
      return null;
    case 'conflict':
      return (
        <StatusCard
          warn
          title="We found another payment"
          body="Please talk to us before you pay again."
          action={help()}
        />
      );
    case 'paymentFailed':
      return (
        <StatusCard
          warn
          title="Payment failed"
          body={`You can still use ${name} until ${day}. Update your payment method to keep it.`}
          action={update}
        />
      );
    case 'webPaymentFailed':
      return (
        <StatusCard
          warn
          title="Payment failed"
          body={`You can still use ${name} until ${day}. We will try your card again.`}
        />
      );
    case 'retrying':
      return (
        <StatusCard
          warn
          title={`${c.company} is retrying your payment`}
          body="You’re on Free for now. Don’t subscribe again."
          action={update}
        />
      );
    case 'pauseBooked':
      return (
        <StatusCard
          title={`Your plan pauses on ${s.pauseAt ? dayMonth(s.pauseAt) : ''}`}
          body={`You have ${name} until then.`}
          action={manage}
        />
      );
    case 'paused':
      return (
        <StatusCard
          title="Your plan is paused"
          body={`You’re on Free${s.resumeAt ? ` until ${dayMonth(s.resumeAt)}` : ''}. Google Play will try to renew then.`}
          action={manage}
        />
      );
    case 'cancelled':
      return (
        <StatusCard
          title="Cancelled"
          body={`You have ${name} until ${day}. Then you go to Free.`}
          action={
            s.store || c.actions.manageWeb ? (
              <PaperButton
                label="Turn renewal back on"
                kind="secondary"
                external
                onPressed={() => (s.store ? c.manageStore() : c.openPortal())}
              />
            ) : undefined
          }
        />
      );
    case 'changeBooked': {
      const max = c.preview?.habitsMax,
        have = c.preview?.habits?.length;
      return (
        <StatusCard
          title={`${tierLabel(s.nextTier ?? '')} starts on ${day}`}
          body={
            c.habitsOver > 0 && max != null && have != null
              ? `You have ${have} habits. Choose ${max} to keep.`
              : `You keep ${name} until then.`
          }
          action={
            c.habitsOver > 0 ? (
              <PaperButton label="Choose habits" onPressed={() => openKeepHabits(nav, c)} />
            ) : undefined
          }
        />
      );
    }
    case 'ended':
      return (
        <StatusCard
          title={s.endedAt ? `${name} ended on ${dayMonth(s.endedAt)}` : `${name} ended`}
          body="You’re on Free."
        />
      );
    case 'refunded':
    case 'revoked':
      return (
        <StatusCard
          title={notice === 'refunded' ? `${c.company} refunded your payment` : `${c.company} ended your ${name} plan`}
          body="You’re on Free now."
          action={help(true)}
        />
      );
  }
}
function Actions({ c, s, notice }: Props) {
  const nav = useNavigation(),
    sheets = useSheets(),
    p = usePaper();
  const a: BillingActions = c.actions;
  async function cancel() {
    const end = s.renewsAt ?? s.accessEndsAt,
      name = tierLabel(s.planTier ?? s.tier);
    const ok = await sheets.showGlassConfirm({
      title: 'Stop automatic renewal?',
      message: `You keep ${name}${end ? ` until ${dayMonth(end)}` : ''}. Then you go to Free.`,
      confirmLabel: 'Stop renewal',
      cancelLabel: 'Keep my plan',
    });
    if (!ok) return;
    const problem = await c.cancelWeb();
    if (!problem) {
      await c.loadPreview();
      return;
    }
    await c.load();
    if (!c.error && c.status?.autoRenew)
      await sheets.showErrorSheet({ problem, screen: 'subscription', doing: 'stop renewal', onRetry: cancel });
  }
  if (!s.hasAccess || notice === 'paymentFailed') return null;
  const buttons: ReactNode[] = [];
  let by = '';
  if (s.store && a.manageStore) {
    const change = a.changePlan && notice !== 'changeBooked' && notice !== 'cancelled' && notice !== 'pauseBooked';
    if (change) buttons.push(<PaperButton key="change" label="Change plan" onPressed={() => openChangePlan(nav, c)} />);
    if (notice !== 'cancelled' && notice !== 'pauseBooked')
      buttons.push(
        <PaperButton
          key="manage"
          label={c.manageFailed ? 'Try again' : 'Manage or cancel'}
          kind={change ? 'secondary' : 'primary'}
          external
          onPressed={() => c.manageStore()}
        />,
      );
    by = `You pay through ${c.company}.`;
  } else if (s.source === 'web' && a.manageWeb) {
    if (notice !== 'cancelled')
      buttons.push(
        <PaperButton
          key="portal"
          label="Manage subscription"
          kind="secondary"
          external
          onPressed={c.opening ? undefined : () => c.openPortal()}
        />,
      );
    by = 'You pay on the web.';
  } else if (s.source === 'web' && a.cancelInApp) {
    buttons.push(<PaperButton key="plans" label="See plans" kind="secondary" onPressed={() => openWebPlans(nav, c)} />);
    if (s.autoRenew && notice !== 'cancelled')
      buttons.push(<PaperButton key="cancel" label="Cancel subscription" kind="danger" onPressed={cancel} />);
    by = 'You subscribed on the web.';
  }
  return buttons.length ? (
    <View style={{ gap: 12, marginTop: 20 }}>
      {buttons}
      <Text style={{ fontSize: 15, color: p.muted, textAlign: 'center' }}>{by}</Text>
    </View>
  ) : null;
}
function ComingRows({ c, s, notice }: Props) {
  const nav = useNavigation();
  if (notice !== 'cancelled' || s.downgradeBooked) return null;
  const coming = c.planFor(c.comingTier),
    now = c.planFor(s.planTier),
    until = s.accessEndsAt ?? s.renewsAt;
  const habits = c.habitsOver > 0 && coming?.habitsMax != null;
  const strava = now && hasStrava(now) && coming && !hasStrava(coming);
  if (!habits && !strava) return null;
  return (
    <GlassSection title={until ? `On ${dayMonth(until)}` : 'When it ends'}>
      {habits && (
        <GlassRow
          title={`Choose ${coming.habitsMax} habits to keep`}
          subtitle={`You have ${c.preview?.habits?.length ?? 0}`}
          onTap={() => openKeepHabits(nav, c)}
        />
      )}
      {strava && <GlassRow title="Strava stops ticking habits" subtitle="You tick them yourself. Your streaks stay." />}
    </GlassSection>
  );
}
function planLine(c: SubscriptionController, s: BillingStatus, notice: PlanNotice) {
  const until = s.accessEndsAt ?? s.renewsAt;
  if (c.offline) {
    const at = s.checkedAt;
    if (at)
      return `Last checked ${at.toDateString() === new Date().toDateString() ? 'today' : longDate(at)} at ${String(at.getHours()).padStart(2, '0')}:${String(at.getMinutes()).padStart(2, '0')}`;
  } else if (notice === 'conflict') return 'Active';
  else if (s.hasAccess && s.autoRenew && !s.pauseAt && !s.downgradeBooked && s.renewsAt)
    return `Renews on ${longDate(s.renewsAt)}`;
  else if (s.hasAccess && until) return `Until ${longDate(until)}`;
  return !s.hasAccess || s.tier === 'free' ? 'You can keep using Free.' : null;
}
export function SubscriptionView({ controller }: { controller?: SubscriptionController | null }) {
  const c = useSubscriptionController(controller),
    nav = useNavigation();
  useEffect(() => {
    if (!c) return;
    if (!controller) void c.load();
    const sub = AppState.addEventListener('change', state => {
      if (state === 'active') void c.load();
    });
    return () => sub.remove();
  }, [controller, c]);
  if (!c)
    return (
      <BillingMessagePage
        wisp="wave"
        happy
        title="Hello there"
        body="Sign in to see your plan."
        actions={<PaperButton label="Sign in" onPressed={() => nav.selectTab('today')} />}
      />
    );
  if (c.loading)
    return <BillingMessagePage wisp="search" busy title="Checking your plan…" body="This only takes a moment." />;
  if (c.error)
    return (
      <GlassPage title="Subscription">
        <ErrorPage problem={c.error} screen="subscription" doing="open your plan" onRetry={() => c.load()} />
      </GlassPage>
    );
  const s = c.status;
  if (!s) return null;
  const notice = s.notice({ webLink: c.actions.manageWeb }),
    shown = s.hasAccess ? s.tier : 'free',
    paid = shown !== 'free';
  const plan = s.hasAccess ? c.plan : c.planFor(shown),
    perks = plan ? planPerks(plan) : [];
  const freeze = plan && paid ? freezePerk(plan) : null;
  if (freeze) perks.push(freeze);
  const legal = <LegalLinks onRestore={c.actions.restore || s.store ? () => openRestore(nav, c) : undefined} />;
  const canBuy = !s.hasAccess && c.actions.canBuy && !s.waiting && s.state !== 'retrying' && s.state !== 'paused';
  const dock = c.offline ? (
    <PaperButton label="Try again" onPressed={() => c.load()} />
  ) : canBuy ? (
    <View>
      <PaperButton label="See plans" onPressed={() => openPlanPicker(nav, c)} />
      <LegalLinks onRestore={() => openRestore(nav, c)} />
    </View>
  ) : null;
  return (
    <GlassPage title="Subscription" onRefresh={() => c.load()} dock={dock} footer={dock ? undefined : legal}>
      {c.offline && <BillingBanner title="You’re offline" body="Connect to check your plan." />}
      {c.manageFailed && (
        <BillingBanner
          error
          title={`We couldn’t open ${c.storeName}`}
          body="Open it yourself. Use the account you paid with. Choose Subscriptions, then LazyTax."
        />
      )}
      {c.openError && (
        <ErrorCard
          problem={c.openError}
          screen="subscription"
          doing="open the billing page"
          onRetry={() => c.openPortal()}
          onDismiss={() => c.clearOpenError()}
        />
      )}
      <Notice c={c} s={s} notice={notice} />
      <PlanNote
        tier={shown}
        title={`You're on ${tierLabel(shown)}${paid ? '!' : ''}`}
        line={planLine(c, s, notice)}
        perks={perks}
        ps={
          paid && plan && isStarterWeekly(plan.freezePolicy) && plan.freezeBase > 0
            ? 'P.S. Do every habit for a week. Get 1 freeze!'
            : null
        }
      />
      <ComingRows c={c} s={s} notice={notice} />
      <Actions c={c} s={s} notice={notice} />
    </GlassPage>
  );
}
