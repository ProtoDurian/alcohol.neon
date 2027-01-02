import { type ReactNode, useEffect, useReducer, useRef, useState } from 'react';
import { Image, Text, View } from 'react-native';
import { hand, usePaper } from '../../theme';
import { PaperButton, Pressable, useNavigation } from '../../ui';
import type { HintStore } from '../subscription/hintStore';
import { openPlanPicker } from '../subscription/planPickerView';
import type { SubscriptionController } from '../subscription/subscriptionController';
import { tierLabel } from '../subscription/tier';
import { daysBeforeHint, hintKey, planLine, roomLine, stageTier, thanks } from './planStageRules';

const stage = 138;

/** Me's plan stage: Wisp sits on the profile card and holds up the plan's name. */
export function PlanStage({
  controller,
  store,
  name,
  daysUsed,
  children,
}: {
  controller: SubscriptionController | null;
  store: HintStore;
  name: string | null;
  daysUsed: number | null;
  children: ReactNode;
}) {
  const p = usePaper();
  const nav = useNavigation();
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  const asked = useRef(false);
  const [hint, setHint] = useState(false);
  const tier = stageTier(controller?.tier);
  useEffect(() => controller?.subscribe(redraw), [controller]);
  // Free's hint: asked once per screen, shown once zinc says the app may sell.
  useEffect(() => {
    if (asked.current || !controller || tier !== 'free' || (daysUsed ?? 0) < daysBeforeHint) return;
    asked.current = true;
    void (async () => {
      if (!(await store.due(hintKey, new Date()))) return;
      await controller.load();
      if (controller.actions.canBuy && controller.nextPlan) setHint(true);
    })();
  }, [controller, store, tier, daysUsed]);
  if (!controller || !tier) return <View style={{ paddingTop: 8 }}>{children}</View>;

  const handText = { ...hand, fontSize: 25, lineHeight: 26, color: p.ink };
  const next = controller.nextPlan;
  const seePro = async () => {
    if (await openPlanPicker(nav, controller, { why: 'habits' })) await controller.loadStatus();
  };
  const plan = controller.plan;
  return (
    <View>
      <View style={{ paddingTop: stage }}>{children}</View>
      {tier === 'free' ? (
        hint && (
          <View style={{ position: 'absolute', left: 4, top: 4, width: 192 }}>
            <Text style={handText}>{roomLine(next)}</Text>
            <View style={{ marginTop: 10, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 6 }}>
              <PaperButton label={`See ${tierLabel('pro')}`} small expand={false} onPressed={() => void seePro()} />
              <Pressable
                scale={0.94}
                onTap={() => {
                  setHint(false);
                  void store.notNow(hintKey, new Date());
                }}
              >
                <View style={{ minHeight: 44, justifyContent: 'center', paddingHorizontal: 6 }}>
                  <Text style={{ color: p.link, fontSize: 15, fontWeight: '600' }}>Not now</Text>
                </View>
              </Pressable>
            </View>
          </View>
        )
      ) : (
        <View style={{ position: 'absolute', left: 4, top: 4, width: 192 }}>
          <Text style={handText}>{thanks(name)}</Text>
          {plan && <Text style={{ marginTop: 6, fontSize: 14, lineHeight: 20, color: p.muted }}>{planLine(plan)}</Text>}
        </View>
      )}
      <PlanSign tier={tier} />
      <Image
        source={require('../../../assets/brand/wisp/hold.webp')}
        resizeMode="contain"
        importantForAccessibility="no-hide-descendants"
        style={{ position: 'absolute', right: 14, top: stage + 7 - 149, width: 132, height: 149 }}
      />
    </View>
  );
}

const signs = {
  free: [
    ['#fffcf4', '#513523'],
    ['#48485c', '#fff3e2'],
  ],
  pro: [
    ['#c6e8fc', '#235b82'],
    ['#215078', '#c9ebff'],
  ],
  ultimate: [
    ['#ffdf9f', '#7c3d19'],
    ['#6b432c', '#ffd09a'],
  ],
} as const;

/** The paper sign Wisp holds up. */
function PlanSign({ tier }: { tier: keyof typeof signs }) {
  const p = usePaper();
  const [fill, ink] = signs[tier][p.dark ? 1 : 0];
  return (
    <View
      accessible
      accessibilityLabel={`${tierLabel(tier)} plan`}
      style={{
        position: 'absolute',
        right: 7,
        top: stage - 120 - 58,
        width: 146,
        height: 58,
        padding: 4,
        backgroundColor: fill,
        borderTopColor: p.rim,
        borderTopWidth: 1,
        borderTopLeftRadius: 4,
        borderTopRightRadius: 6,
        borderBottomRightRadius: 5,
        borderBottomLeftRadius: 7,
        overflow: 'hidden',
        transform: [{ rotate: '-2deg' }],
        boxShadow: p.dark ? '0px 2px 4px #00000088' : '0px 2px 4px #14304a24, 0px 5px 12px -5px #14304a52',
      }}
    >
      <Image
        source={require('../../../assets/grain.png')}
        resizeMode="repeat"
        style={{ position: 'absolute', top: 0, left: 0, width: 146, height: 58, opacity: 0.45 }}
      />
      <View
        style={{
          flex: 1,
          alignItems: 'center',
          borderWidth: 1.5,
          borderColor: `${ink}47`,
          borderTopLeftRadius: 3,
          borderTopRightRadius: 5,
          borderBottomRightRadius: 4,
          borderBottomLeftRadius: 6,
        }}
      >
        <Text numberOfLines={1} style={{ ...hand, fontSize: 29, lineHeight: 36, color: ink }}>
          {tierLabel(tier)}
        </Text>
      </View>
    </View>
  );
}
