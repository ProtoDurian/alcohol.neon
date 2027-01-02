import { useEffect, useRef, useState } from 'react';
import { Text, View } from 'react-native';
import { hand, usePaper } from '../../theme';
import { GlassTextButton, PaperButton, PaperCard, useNavigation } from '../../ui';
import { BillingNoticeMemory } from './billingNotices';
import { hasStrava } from './planPerks';
import { openPlanPicker } from './planPickerView';
import { type SubscriptionController, useSubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';

type Hint = { kind: 'upgrade' | 'thanks'; controller: SubscriptionController };
let shown: Hint | null = null;
let checked = false;
export function PlanHint({
  user,
  daysUsed,
  controller,
  today,
}: {
  user: string;
  daysUsed: number;
  controller?: SubscriptionController | null;
  today?: Date;
}) {
  const p = usePaper(),
    nav = useNavigation(),
    c = useSubscriptionController(controller);
  const [hint, setHint] = useState(shown);
  const prior = useRef(daysUsed);
  const memory = BillingNoticeMemory.instance;
  useEffect(() => {
    const reached = prior.current < 7 && daysUsed >= 7;
    prior.current = daysUsed;
    if (!c || (!controller && checked && (!reached || shown))) return;
    checked = true;
    let active = true;
    async function check(plan: SubscriptionController) {
      await plan.loadStatus();
      const s = plan.status;
      if (!s) return;
      const tier = s.tier.toLowerCase(),
        day = today ?? new Date();
      let kind: Hint['kind'];
      if (tier === 'free') {
        if (daysUsed < 7 || !(await memory.upgradeNote(user, day))) return;
        await plan.load();
        if (!plan.nextPlan || !(plan.actions.canBuy || plan.actions.changePlan)) return;
        kind = 'upgrade';
      } else if ((tier === 'pro' || tier === 'ultimate') && s.hasAccess) {
        if (!(await memory.thanksNote(user, tier, day))) return;
        kind = 'thanks';
      } else return;
      shown = { kind, controller: plan };
      if (active) setHint(shown);
    }
    void check(c);
    return () => {
      active = false;
    };
  }, [c, controller, daysUsed, today, user]);
  if (!hint) return null;
  const plan = hint.controller,
    upgrade = hint.kind === 'upgrade',
    next = plan.nextPlan;
  if (upgrade && !next) return null;
  const tier = plan.status?.tier.toLowerCase() ?? '';
  const name = tierLabel(upgrade ? (next?.key ?? 'pro') : tier);
  const habits = next?.habitsUnlimited || next?.habitsMax == null ? 'unlimited habits' : `${next.habitsMax} habits`;
  const strava = next && hasStrava(next) && !(plan.plan && hasStrava(plan.plan));
  function close() {
    shown = null;
    setHint(null);
  }
  async function seePlans() {
    if (plan.actions.canBuy) await openPlanPicker(nav, plan, { why: 'habits' });
    else await nav.open('subscription');
    await plan.loadStatus();
    if (plan.status?.tier.toLowerCase() !== 'free') close();
  }
  return (
    <View style={{ marginTop: 20, transform: [{ rotate: '-0.7deg' }] }}>
      <PaperCard padding={18} radius={5}>
        <Text style={{ ...hand, fontSize: 30, color: p.ink }}>{upgrade ? 'Nice work today!' : 'Thank you!'}</Text>
        <Text style={{ color: p.ink, fontSize: 16, lineHeight: 22 }}>
          {upgrade
            ? `You’re on the Free plan. ${name} gives you ${habits}${strava ? ' and Strava' : ''}.`
            : `You’re on ${name} now. Your plan helps keep LazyTax going.`}
        </Text>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12, marginTop: 10 }}>
          <PaperButton
            label={upgrade ? `See ${name}` : 'OK'}
            kind={upgrade ? 'primary' : 'secondary'}
            expand={false}
            onPressed={
              upgrade
                ? seePlans
                : () => {
                    void memory.thanksOk(user, tier);
                    close();
                  }
            }
          />
          {upgrade && (
            <GlassTextButton
              label="Not now"
              onPressed={() => {
                void memory.upgradeNotNow(user, today ?? new Date());
                close();
              }}
            />
          )}
        </View>
      </PaperCard>
    </View>
  );
}
PlanHint.reset = () => {
  checked = false;
  shown = null;
};
