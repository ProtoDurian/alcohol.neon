import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState } from 'react-native';
import { type Navigation, PaperButton, useNavigation } from '../../ui';
import { BillingMessagePage, BillingTextButton, openOutside, useSwitchAccount, type WispPose } from './billingWidgets';
import { planPerks } from './planPerks';
import type { BillingEnd, SubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';
export const supportUrl = 'mailto:support@lazytax.club';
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
export function dayMonth(d: Date) {
  return `${d.getDate()} ${months[d.getMonth()]}`;
}
export function longDate(d: Date) {
  return `${dayMonth(d)} ${d.getFullYear()}`;
}
export type PickerBanner = 'none' | 'cancelled' | 'priceChanged' | 'noAnswer';
type Props = { controller: SubscriptionController };
type StatusProps = Props & {
  tier?: string;
  wisp: WispPose;
  title: string;
  body: string;
  secondLabel: string;
  secondAccent?: boolean;
  onSecond?: () => unknown;
};
export async function showBillingEnd(
  nav: Navigation,
  c: SubscriptionController,
  end: BillingEnd,
  { tier, retry }: { tier: string; retry: () => Promise<BillingEnd> },
): Promise<PickerBanner | null> {
  if (!c.current) return 'none';
  const controller = c;
  let ok = false;
  switch (end) {
    case 'confirmed':
      ok = true;
      break;
    case 'checking':
      ok = (await nav.open<boolean>('checking-purchase', { controller, tier })) === true;
      break;
    case 'cancelled':
    case 'priceChanged':
      return end;
    case 'pending':
      ok =
        (await nav.open<boolean>('status-check', {
          controller,
          tier,
          wisp: 'nap',
          title: c.ios ? 'Waiting for approval' : 'Payment pending',
          body: c.ios
            ? 'A parent needs to say yes in Ask to Buy. You keep Free until then.'
            : 'Follow the steps in Google Play to finish. You keep Free until then.',
          secondLabel: 'Done',
        })) === true;
      break;
    case 'webOpened':
      ok =
        (await nav.open<boolean>('status-check', {
          controller,
          tier,
          wisp: 'sit',
          title: 'Finish in your browser',
          body: 'Come back here when you are done. We will check for you.',
          secondLabel: 'Open the page again',
          secondAccent: true,
          onSecond: () => c.buy(tier),
        })) === true;
      break;
    case 'unsure':
      ok =
        (await nav.open<boolean>('status-check', {
          controller,
          tier,
          wisp: 'search',
          title: 'Don’t pay again',
          body: 'We’re still checking your payment. You may have paid already.',
          secondLabel: 'Get help',
          secondAccent: true,
          onSecond: () => openOutside(supportUrl),
        })) === true;
      break;
    case 'otherAccount':
      await nav.open('other-account', { controller });
      return 'none';
    case 'conflict':
      await c.load();
      return null;
    default:
      if (await nav.open<boolean>('status-check', { controller, failed: true }))
        return showBillingEnd(nav, c, await retry(), { tier, retry });
      return 'none';
  }
  if (!ok || !c.current) return 'none';
  await nav.open('billing-success', { controller, tier });
  return null;
}
export function SuccessPage({ controller: c, tier, restored = false }: Props & { tier: string; restored?: boolean }) {
  const nav = useNavigation(),
    s = c.status,
    name = tierLabel(s?.tier ?? tier);
  const title =
    s?.nextTier === tier && s.tier !== tier
      ? `${tierLabel(tier)} starts on ${dayMonth(s.renewsAt ?? s.accessEndsAt ?? new Date())}`
      : restored
        ? c.restoredWasActive
          ? `${name} is already active`
          : `${name} is back!`
        : `You’re on ${name}!`;
  const plan = c.planFor(s?.tier ?? tier);
  return (
    <BillingMessagePage
      wisp="cheer"
      happy
      back={false}
      title={title}
      body={s?.renewsAt ? `Renews on ${longDate(s.renewsAt)}.` : 'Thank you.'}
      ticks={restored || !plan ? [] : planPerks(plan)}
      actions={<PaperButton label="Done" onPressed={() => nav.pop()} />}
    />
  );
}
export function CheckingPurchasePage({ controller, tier }: Props & { tier: string }) {
  const nav = useNavigation();
  useEffect(() => {
    let active = true,
      busy = false;
    const timer = setInterval(async () => {
      if (busy) return;
      busy = true;
      const ok = await controller.checkStatus(tier);
      busy = false;
      if (ok && active) {
        clearInterval(timer);
        nav.pop(true);
      }
    }, 5000);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, [controller, nav, tier]);
  return (
    <BillingMessagePage
      wisp="search"
      back={false}
      busy
      title="Checking your purchase…"
      body="You can leave this screen. We will keep checking."
      actions={<BillingTextButton label="Leave" onPressed={() => nav.pop()} />}
    />
  );
}
export function StatusCheckPage({
  controller,
  tier,
  wisp,
  title,
  body,
  secondLabel,
  secondAccent = false,
  onSecond,
}: StatusProps) {
  const nav = useNavigation();
  const [checking, setChecking] = useState(false),
    [notYet, setNotYet] = useState(false);
  const active = useRef(true),
    busy = useRef(false);
  const check = useCallback(async () => {
    if (busy.current) return;
    busy.current = true;
    setChecking(true);
    const ok = await controller.checkStatus(tier);
    busy.current = false;
    if (!active.current) return;
    if (ok) nav.pop(true);
    else {
      setChecking(false);
      setNotYet(true);
    }
  }, [controller, nav, tier]);
  useEffect(() => {
    active.current = true;
    const sub = AppState.addEventListener('change', state => {
      if (state === 'active') void check();
    });
    return () => {
      active.current = false;
      sub.remove();
    };
  }, [check]);
  return (
    <BillingMessagePage
      wisp={wisp}
      title={title}
      body={body}
      note={notYet ? 'Nothing yet. Check again in a moment.' : null}
      actions={
        <>
          <PaperButton label="Check status" busy={checking} onPressed={check} />
          <BillingTextButton
            label={secondLabel}
            muted={!secondAccent}
            onPressed={() => (onSecond ? onSecond() : nav.pop())}
          />
        </>
      }
    />
  );
}
export function PaymentFailedPage() {
  const nav = useNavigation();
  return (
    <BillingMessagePage
      wisp="puzzled"
      title="Payment failed"
      body="Your plan hasn’t changed. Check your payment method, then try again."
      actions={
        <>
          <PaperButton label="Try again" onPressed={() => nav.pop(true)} />
          <BillingTextButton label="Not now" onPressed={() => nav.pop()} />
        </>
      }
    />
  );
}
export function OtherAccountPage({ controller }: Props) {
  const switchAccount = useSwitchAccount();
  return (
    <BillingMessagePage
      wisp="puzzled"
      title="This plan is on another account"
      body={`Your ${controller.ios ? 'Apple' : 'Google'} account already pays for another LazyTax account. Sign in to that one.`}
      note="You haven’t been charged."
      actions={
        <>
          <PaperButton label="Switch account" onPressed={switchAccount} />
          <BillingTextButton label="Get help" muted={false} onPressed={() => openOutside(supportUrl)} />
        </>
      }
    />
  );
}
export async function openRestore(nav: Navigation, controller: SubscriptionController) {
  await nav.open('restore', { controller });
}
export function RestorePage({ controller: c }: Props) {
  const nav = useNavigation();
  const [end, setEnd] = useState<BillingEnd | null>(null);
  const run = useCallback(async () => {
    setEnd(null);
    setEnd(await c.restore());
  }, [c]);
  useEffect(() => {
    void run();
  }, [run]);
  const close = <BillingTextButton label="Not now" onPressed={() => nav.pop()} />;
  const retry = <PaperButton label="Try again" onPressed={run} />;
  const help = () => openOutside(supportUrl);
  switch (end) {
    case null:
      return (
        <BillingMessagePage
          wisp="search"
          back={false}
          busy
          title="Checking past purchases…"
          body="You won’t be charged."
        />
      );
    case 'confirmed':
      return <SuccessPage controller={c} tier={c.status?.tier ?? 'pro'} restored />;
    case 'otherAccount':
      return <OtherAccountPage controller={c} />;
    case 'nothingFound':
      return (
        <BillingMessagePage
          wisp="puzzled"
          title="No active purchase found"
          body={`Check that you use the ${c.ios ? 'Apple' : 'Google'} account you paid with.`}
          actions={
            <>
              {retry}
              <BillingTextButton label="Get help" muted={false} onPressed={help} />
            </>
          }
        />
      );
    case 'noOwner':
      return (
        <BillingMessagePage
          wisp="search"
          title="We couldn’t match this purchase"
          body="Please don’t buy again. We can sort it out."
          actions={
            <>
              <PaperButton label="Get help" onPressed={help} />
              {close}
            </>
          }
        />
      );
    default:
      return (
        <BillingMessagePage
          wisp="puzzled"
          title="We couldn’t check"
          body="Your purchases are safe. Try again in a moment."
          actions={
            <>
              {retry}
              {close}
            </>
          }
        />
      );
  }
}
