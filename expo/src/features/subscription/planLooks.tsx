import { type ReactNode, useEffect } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Circle, Defs, LinearGradient, Path, Rect, Stop } from 'react-native-svg';
import type { PlanRes } from '../../api/zinc';
import { glassMotion, hand, usePaper } from '../../theme';
import { PaperCard, Pressable, useReducedMotion, Wisp, type WispClip } from '../../ui';
import { compareRows } from './planPerks';
import { tierLabel } from './tier';

function planClip(tier?: string | null): WispClip {
  return tier === 'pro' ? 'lookAround' : tier === 'ultimate' ? 'crawl' : 'crawlNap';
}
function HandTick({ size }: { size: number }) {
  const p = usePaper();
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      <Path
        d="M4 13.5 C6 14.7 7.5 16.5 8.6 18.8 C11 12.5 14.5 8 20.5 4.5"
        fill="none"
        stroke={p.accent}
        strokeWidth={3}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </Svg>
  );
}

export function PlanNote({
  tier,
  title,
  line,
  perks = [],
  ps,
}: {
  tier: string;
  title: string;
  line?: string | null;
  perks?: string[];
  ps?: string | null;
}) {
  const p = usePaper();
  return (
    <View style={{ paddingTop: 84 }}>
      <PaperCard padding={20} color={p.glass} radius={5} style={{ paddingTop: 24, borderBottomRightRadius: 26 }}>
        <Text style={{ ...hand, fontSize: 34, color: p.ink }}>{title}</Text>
        {line && <Text style={{ color: p.muted, fontSize: 15 }}>{line}</Text>}
        <View style={{ marginTop: 12 }}>
          {perks.map(perk => (
            <View
              key={perk}
              style={{
                flexDirection: 'row',
                gap: 12,
                paddingVertical: 7,
                borderBottomWidth: 1.5,
                borderStyle: 'dashed',
                borderColor: p.separator,
              }}
            >
              <HandTick size={22} />
              <Text style={{ ...hand, fontSize: 25, color: p.ink, flex: 1 }}>{perk}</Text>
            </View>
          ))}
        </View>
        {ps && <Text style={{ ...hand, fontSize: 22, color: p.link, marginTop: 14 }}>{ps}</Text>}
      </PaperCard>
      <View pointerEvents="none" style={{ position: 'absolute', left: 44, top: 109 - (220 * 540) / 860 }}>
        <Wisp clip={planClip(tier)} width={220} />
      </View>
    </View>
  );
}
type PlanCardsProps = {
  plans: PlanRes[];
  lit?: string | null;
  mine?: string | null;
  lead?: string;
  price?: (p: PlanRes) => string | null;
  onSelect?: (key: string) => void;
};
// The card's frame: border 1 to 2.5, padding 14 to 12.5 and 12 to 10.5, and
// the gradient tint all follow one 0 to 1 value over 220 ms, linear.
function PlanCardFrame({ on, children }: { on: boolean; children: ReactNode }) {
  const p = usePaper();
  const still = useReducedMotion();
  const level = useSharedValue(on ? 1 : 0);
  useEffect(() => {
    level.value = withTiming(on ? 1 : 0, { duration: still ? 0 : glassMotion.fast, easing: Easing.linear });
  }, [level, on, still]);
  const frame = useAnimatedStyle(() => ({
    borderWidth: 1 + 1.5 * level.value,
    borderColor: interpolateColor(level.value, [0, 1], [p.separator, p.accent]),
    paddingHorizontal: 14 - 1.5 * level.value,
    paddingVertical: 12 - 1.5 * level.value,
  }));
  const wash = useAnimatedStyle(() => ({ opacity: level.value }));
  return (
    <Animated.View style={[{ borderRadius: 20, backgroundColor: p.glass, flex: 1 }, frame]}>
      <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, wash]}>
        <Svg width="100%" height="100%">
          <Defs>
            <LinearGradient id="selected" x1="0" y1="0" x2="1" y2="1">
              <Stop offset="0.3" stopColor={p.pop} stopOpacity={0} />
              <Stop offset="1" stopColor={p.pop} stopOpacity={0.45} />
            </LinearGradient>
          </Defs>
          <Rect width="100%" height="100%" rx={18} fill="url(#selected)" />
        </Svg>
      </Animated.View>
      {children}
    </Animated.View>
  );
}
export function PlanCards({ plans, lit, mine, lead, price, onSelect }: PlanCardsProps) {
  const p = usePaper();
  return (
    <View style={{ flexDirection: 'row', gap: 10, marginBottom: 12 }}>
      {plans.map(plan => {
        const key = plan.key ?? '',
          on = key === lit;
        return (
          <View key={key} style={{ flex: 1 }}>
            <View style={{ height: 84, justifyContent: 'flex-end', padding: 6 }}>
              {!on && lead && <Text style={{ color: p.muted, fontSize: 16 }}>{lead}</Text>}
            </View>
            <Pressable label={tierLabel(key)} onTap={onSelect ? () => onSelect(key) : undefined} style={{ flex: 1 }}>
              <PlanCardFrame on={on}>
                <Text style={{ ...hand, fontSize: 27, color: p.ink }}>{tierLabel(key)}</Text>
                {price && <Text style={{ fontSize: 22, fontWeight: '700', color: p.ink }}>{price(plan) ?? '…'}</Text>}
                <View style={{ flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 4 }}>
                  {price && <Text style={{ fontSize: 14, color: p.muted }}>a month</Text>}
                  {key === mine && (
                    <Text
                      style={{
                        color: p.accent,
                        fontWeight: '700',
                        backgroundColor: p.dark ? '#215078' : '#d4efff',
                        borderRadius: 7,
                        paddingHorizontal: 8,
                        paddingVertical: 2,
                      }}
                    >
                      Your plan
                    </Text>
                  )}
                </View>
                {price && key !== mine && (
                  <Svg width={24} height={24} style={{ position: 'absolute', top: 11, right: 11 }}>
                    <Circle
                      cx={12}
                      cy={12}
                      r={10}
                      fill={on ? p.accent : 'none'}
                      stroke={on ? p.accent : p.muted}
                      strokeWidth={2}
                    />
                    {on && (
                      <Path d="M6 12l4 4 8-8" stroke={p.glass} strokeWidth={2} strokeLinecap="round" fill="none" />
                    )}
                  </Svg>
                )}
              </PlanCardFrame>
            </Pressable>
            {on && (
              <View
                pointerEvents="none"
                style={{
                  position: 'absolute',
                  top: 104 - (184 * 540) / 860,
                  left: -60,
                  right: -60,
                  alignItems: 'center',
                }}
              >
                <Wisp clip={planClip(key)} width={184} />
              </View>
            )}
          </View>
        );
      })}
    </View>
  );
}
export function CompareCard({ plans, lit, why }: { plans: PlanRes[]; lit?: string | null; why?: string | null }) {
  const p = usePaper();
  const rows = [
    { key: 'header', label: '', values: plans.map(item => tierLabel(item.key ?? '')) },
    ...compareRows(plans),
  ];
  return (
    <PaperCard style={{ overflow: 'hidden' }}>
      {rows.map(row => (
        <View
          key={row.key}
          style={{ flexDirection: 'row', borderTopWidth: row.key === 'header' ? 0 : 0.5, borderColor: p.separator }}
        >
          <Text
            style={{
              flex: 1,
              paddingLeft: 14,
              color: p.ink,
              fontWeight: why === row.key ? '700' : '400',
              paddingVertical: 9,
              fontSize: 15,
            }}
          >
            {row.label}
          </Text>
          {row.values.map((value, i) => (
            <View
              key={plans[i].key ?? i}
              style={{
                width: plans.length < 3 ? 86 : i === plans.length - 1 ? 76 : 60,
                minHeight: row.key === 'header' ? 44 : 37,
                alignItems: 'center',
                justifyContent: 'center',
                backgroundColor: plans[i].key === lit ? p.highlight : undefined,
              }}
            >
              {value === true ? (
                <HandTick size={20} />
              ) : (
                <Text
                  style={{
                    textAlign: 'center',
                    color: row.key === 'header' && plans[i].key !== lit ? p.muted : p.ink,
                    fontWeight: plans[i].key === lit ? '700' : row.key === 'header' ? '600' : '400',
                    fontSize: 14,
                  }}
                >
                  {value === false ? '–' : value}
                </Text>
              )}
            </View>
          ))}
        </View>
      ))}
    </PaperCard>
  );
}
export function PlanPanel({ children }: { children: ReactNode }) {
  return <PaperCard padding={14}>{children}</PaperCard>;
}
export function PlanFact({ title, subtitle }: { title: string; subtitle?: string }) {
  const p = usePaper();
  return (
    <View style={{ paddingVertical: 10 }}>
      <Text style={{ fontSize: 17, color: p.ink, fontWeight: '500' }}>{title}</Text>
      {subtitle && <Text style={{ color: p.muted }}>{subtitle}</Text>}
    </View>
  );
}
