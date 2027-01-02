import type { PlanRes, ProtectionBalanceRes } from '../../api/zinc';
import { NoStakeWords, StakesFeature } from '../../config/features';
import { tierLabel } from './tier';
export const starterWeeklyPolicy = 'starter-weekly-v1';
export function isStarterWeekly(policy?: string | null) {
  return policy === starterWeeklyPolicy;
}
export function freezeSummary(balance: ProtectionBalanceRes | null, { loading }: { loading: boolean }) {
  if (!balance)
    return loading
      ? { value: '…', label: 'Loading freeze balance' }
      : { value: '·', label: 'Freeze balance unavailable' };
  if (balance.cap <= 0) return { value: 'None', label: 'No freezes on your plan' };
  return {
    value: `${balance.balance}/${balance.cap}`,
    label: `${balance.balance} of ${balance.cap} freezes available`,
  };
}
export function freezeRules(policy: string | null | undefined, plans: PlanRes[]) {
  if (policy == null)
    return StakesFeature.value
      ? 'Automatic. If you miss a scheduled day, a freeze is spent for you. Your streak survives and you’re not charged. You earn them over time, and the cap grows as your streak grows.'
      : NoStakeWords.freezes;
  if (!isStarterWeekly(policy)) return 'Automatic protection for missed days. Availability depends on your plan.';
  const paid = plans.filter(p => p.freezeBase > 0).sort((a, b) => a.priceCents - b.priceCents);
  const starts = paid.length
    ? `${paid.map(p => `${tierLabel(p.key ?? '')} starts with ${p.freezeBase}`).join('; ')}.`
    : 'Paid plans start with a set of freezes.';
  const upgrades = [];
  for (let i = 1; i < paid.length; i++) {
    const prev = paid[i - 1],
      next = paid[i];
    if (next.freezeBase > prev.freezeBase)
      upgrades.push(
        `Your first upgrade from ${tierLabel(prev.key ?? '')} to ${tierLabel(next.key ?? '')} adds ${next.freezeBase - prev.freezeBase}.`,
      );
  }
  return [
    'One freeze automatically covers all missed habits on the same day.',
    starts,
    ...upgrades,
    'Starter freezes are once per account, not every renewal.',
    'Earn 1 for a perfect Sunday–Saturday week, up to your cap.',
    'Complete every due habit; vacation days are excused, but skips, frozen days and misses do not qualify.',
    'A week with nothing completed earns nothing.',
    'Earning starts with your first full week.',
    'Downgrading cuts any freezes above your new cap.',
  ].join(' ');
}
export function freezePerk(p: PlanRes) {
  if (p.freezePolicy == null) return null;
  return p.freezeBase <= 0 ? 'No freezes' : `Up to ${p.freezeBase} freeze${p.freezeBase === 1 ? '' : 's'}`;
}
