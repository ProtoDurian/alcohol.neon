import { useEffect, useRef, useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import Svg, { ClipPath, Defs, Image, Path } from 'react-native-svg';
import { usePaper } from '../../theme';
import { PaperButton, PaperCard, useNavigation } from '../../ui';
import { Hand } from '../../ui/DaySheet';
import { hasStrava } from './planPerks';
import { openPlanPicker } from './planPickerView';
import { type SubscriptionController, useSubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';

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
  const [, redraw] = useState(0);
  const prior = useRef(daysUsed);
  const memory = c?.memory;
  useEffect(() => {
    const reached = prior.current < 7 && daysUsed >= 7;
    prior.current = daysUsed;
    if (!c || (!controller && c.today.hintChecked && (!reached || c.today.hint))) return;
    c.today.hintChecked = true;
    let active = true;
    async function check(plan: SubscriptionController) {
      await plan.loadStatus();
      const s = plan.status;
      if (!s) return;
      const tier = s.tier.toLowerCase(),
        day = today ?? new Date();
      let kind: 'upgrade' | 'thanks';
      if (tier === 'free') {
        if (daysUsed < 7 || !(await plan.memory.upgradeNote(user, day))) return;
        await plan.load();
        if (!plan.nextPlan || !(plan.actions.canBuy || plan.actions.changePlan)) return;
        kind = 'upgrade';
      } else if ((tier === 'pro' || tier === 'ultimate') && s.hasAccess) {
        if (!(await plan.memory.thanksNote(user, tier, day))) return;
        kind = 'thanks';
      } else return;
      if (!plan.current) return;
      plan.today.hint = kind;
      if (active) redraw(n => n + 1);
    }
    void check(c);
    return () => {
      active = false;
    };
  }, [c, controller, daysUsed, today, user]);
  if (!c?.today.hint || !memory) return null;
  const plan = c,
    upgrade = c.today.hint === 'upgrade',
    next = plan.nextPlan;
  if (upgrade && !next) return null;
  const tier = plan.status?.tier.toLowerCase() ?? '';
  const name = tierLabel(upgrade ? (next?.key ?? 'pro') : tier);
  const habits = next?.habitsUnlimited || next?.habitsMax == null ? 'unlimited habits' : `${next.habitsMax} habits`;
  const strava = next && hasStrava(next) && !(plan.plan && hasStrava(plan.plan));
  function close() {
    plan.today.hint = null;
    redraw(n => n + 1);
  }
  async function seePlans() {
    if (plan.actions.canBuy) await openPlanPicker(nav, plan, { why: 'habits' });
    else await nav.open('subscription');
    await plan.loadStatus();
    if (plan.status?.tier.toLowerCase() !== 'free') close();
  }
  return (
    <View style={{ marginTop: 20, marginHorizontal: 16, transform: [{ rotate: '-0.7deg' }] }}>
      <PaperCard
        padding={18}
        radius={5}
        color={p.glass}
        style={{
          paddingTop: 23,
          paddingBottom: 12,
          borderBottomRightRadius: 26,
          boxShadow: p.dark
            ? '0px 2px 4px #00000088, 0px 6px 14px -5px #000000b3'
            : '0px 2px 4px #14304a24, 0px 5px 12px -5px #14304a52',
        }}
      >
        <Svg
          width={92}
          height={23}
          style={{ position: 'absolute', top: -11, alignSelf: 'center', transform: [{ rotate: '-2deg' }] }}
        >
          <Defs>
            <ClipPath id="tape">
              <Path d="M0 0L3 4L0 8L3 12L0 17L3 23H89L92 18L89 14L92 9L89 5L92 0Z" />
            </ClipPath>
          </Defs>
          <Path d="M0 0H92V23H0Z" fill={p.dark ? '#3d7099' : '#b3e3ff'} opacity={0.72} clipPath="url(#tape)" />
          <Image
            href={require('../../../assets/grain.png')}
            width={92}
            height={23}
            opacity={0.45}
            clipPath="url(#tape)"
          />
        </Svg>
        <Hand size={30} gap={-5.4} style={{ lineHeight: 31.5 }}>
          {upgrade ? 'Nice work today!' : 'Thank you!'}
        </Hand>
        <Text style={{ color: p.ink, fontSize: 16, lineHeight: 22.4, letterSpacing: -0.1, marginTop: 5 }}>
          {upgrade
            ? `You’re on the Free plan. ${name} gives you ${habits}${strava ? ' and Strava' : ''}.`
            : `You’re on ${name} now. Your plan helps keep LazyTax going.`}
        </Text>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, marginTop: 10 }}>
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
            <Pressable
              accessibilityRole="button"
              onPress={() => {
                void memory.upgradeNotNow(user, today ?? new Date());
                close();
              }}
              style={{ minHeight: 44, justifyContent: 'center', paddingHorizontal: 6 }}
            >
              <Text style={{ color: p.link, fontSize: 15, fontWeight: '600' }}>Not now</Text>
            </Pressable>
          )}
          <Hand
            size={22}
            gap={-3.96}
            color={p.link}
            accessible={false}
            style={{ lineHeight: 23.1, marginLeft: 'auto', marginRight: 4 }}
          >
            - Wisp
          </Hand>
        </View>
      </PaperCard>
    </View>
  );
}
