import type { PlanRes } from '../../api/zinc';
import type { Navigation } from '../../ui';
import type { SubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';
export type PlanLimit = 'habits' | 'skips' | 'vacations' | 'vacationLength' | 'strava';
export function upgradeLine(limit: PlanLimit, current: PlanRes | null, next: PlanRes) {
  const name = tierLabel(next.key ?? '');
  switch (limit) {
    case 'habits':
      if (next.habitsUnlimited || next.habitsMax == null) return `${name} gives you unlimited habits.`;
      return current?.habitsMax != null && next.habitsMax <= current.habitsMax
        ? null
        : `${name} gives you ${next.habitsMax}.`;
    case 'skips':
      return current && next.skipsMonthly <= current.skipsMonthly
        ? null
        : `${name} gives you ${next.skipsMonthly} each month.`;
    case 'vacations':
      return current && next.vacationWindowsYearly <= current.vacationWindowsYearly
        ? null
        : `${name} gives you ${next.vacationWindowsYearly} a year${next.vacationMaxDays == null ? '' : `, up to ${next.vacationMaxDays} days each`}.`;
    case 'vacationLength':
      return next.vacationMaxDays == null ||
        (current?.vacationMaxDays != null && next.vacationMaxDays <= current.vacationMaxDays)
        ? null
        : `${name} allows up to ${next.vacationMaxDays} days per vacation.`;
    case 'strava':
      return 'It comes with Pro and Ultimate.';
  }
}
type Props = {
  limit: PlanLimit;
  title: string;
  message: string;
  note?: string | null;
  controller?: SubscriptionController | null;
};
export async function showUpgradeSheet(nav: Navigation, props: Props) {
  await nav.open('upgrade', props);
}
export function UpgradeSheet({ limit, title, message, note, controller }: Props) {
  const { useEffect } = require('react') as typeof import('react');
  const { Text, View } = require('react-native') as typeof import('react-native');
  const { usePaper } = require('../../theme') as typeof import('../../theme');
  const { useNavigation, PaperButton, GlassMessageScreen, Glass } = require('../../ui') as typeof import('../../ui');
  const { useSubscriptionController } =
    require('./subscriptionController') as typeof import('./subscriptionController');
  const { WispPicture, BillingTextButton } = require('./billingWidgets') as typeof import('./billingWidgets');
  const { openPlanPicker } = require('./planPickerView') as typeof import('./planPickerView');
  const nav = useNavigation(),
    p = usePaper(),
    c = useSubscriptionController(controller);
  useEffect(() => {
    if (!controller) void c?.load();
  }, [c, controller]);
  const next = c && !c.loading && !c.error ? c.nextPlan : null;
  const canUpgrade = c && next && (c.actions.canBuy || c.actions.changePlan);
  const line = canUpgrade ? upgradeLine(limit, c.plan, next) : null;
  function seePlans() {
    if (!c) return;
    nav.pop();
    if (c.actions.canBuy) void openPlanPicker(nav, c, { why: limit === 'vacationLength' ? 'days' : limit });
    else nav.push('subscription');
  }
  return (
    <GlassMessageScreen
      message={
        <Glass padding={22}>
          <View style={{ gap: 8 }}>
            <WispPicture pose={limit === 'habits' || limit === 'strava' ? 'sit' : 'nap'} height={172} />
            <Text style={{ fontSize: 22, fontWeight: '700', color: p.ink, textAlign: 'center' }}>{title}</Text>
            <Text style={{ fontSize: 17, color: p.muted, textAlign: 'center' }}>{message}</Text>
            {line && (
              <Text style={{ fontSize: 17, fontWeight: '600', color: p.accent, textAlign: 'center' }}>{line}</Text>
            )}
            {note && <Text style={{ fontSize: 15, color: p.ink, textAlign: 'center' }}>{note}</Text>}
            {c?.loading ? (
              <PaperButton label="See plans" busy />
            ) : canUpgrade ? (
              <>
                <PaperButton label="See plans" onPressed={seePlans} />
                <BillingTextButton label="Not now" onPressed={() => nav.pop()} />
              </>
            ) : (
              <PaperButton label="OK" onPressed={() => nav.pop()} />
            )}
          </View>
        </Glass>
      }
    />
  );
}
