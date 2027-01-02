import { type ReactNode, useEffect } from 'react';
import { type StyleProp, StyleSheet, Text, View, type ViewStyle } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Circle, Defs, Line, LinearGradient, Path, Rect, Stop } from 'react-native-svg';
import type { PlanRes } from '../../api/zinc';
import { glassMotion, hand, usePaper } from '../../theme';
import { alpha } from '../../theme/tokens';
import { PaperCard, Pressable, useReducedMotion, Wisp, type WispClip } from '../../ui';
import { useSheetInk } from '../../ui/DaySheet';
import { Icon } from '../profile/icons';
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

/** Under a perk: dashes of 4.5 that take no room, as Flutter paints them. */
function Dashes() {
  const p = usePaper();
  return (
    <Svg width="100%" height={1.5} style={{ position: 'absolute', bottom: 0, left: 0 }}>
      <Line x1={0} x2="100%" y1={0.75} y2={0.75} stroke={p.separator} strokeWidth={1.5} strokeDasharray="4.5 4.5" />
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
  const p = usePaper(),
    { low } = useSheetInk();
  return (
    <View style={{ paddingTop: 84 }}>
      <PaperCard
        padding={20}
        color={p.glass}
        radius={5}
        style={{ paddingTop: 24, borderTopWidth: 0, borderBottomRightRadius: 26, boxShadow: low }}
      >
        <Text style={{ ...hand, fontSize: 34, lineHeight: 37.4, color: p.ink }}>{title}</Text>
        {line && <Text style={{ color: p.muted, fontSize: 15, lineHeight: 21 }}>{line}</Text>}
        <View style={{ marginTop: perks.length ? 12 : 0 }}>
          {perks.map(perk => (
            <View
              key={perk}
              style={{
                flexDirection: 'row',
                alignItems: 'center',
                gap: 12,
                paddingVertical: 7,
              }}
            >
              <Dashes />
              <HandTick size={22} />
              <Text style={{ ...hand, fontSize: 25, lineHeight: 27.5, color: p.ink, flex: 1 }}>{perk}</Text>
            </View>
          ))}
        </View>
        {ps && <Text style={{ ...hand, fontSize: 22, lineHeight: 24.2, color: p.link, marginTop: 14 }}>{ps}</Text>}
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
            <View style={{ height: 84, justifyContent: 'flex-end', paddingHorizontal: 6, paddingBottom: 10 }}>
              {!on && lead && <Text style={{ color: p.muted, fontSize: 16, lineHeight: 20.8 }}>{lead}</Text>}
            </View>
            <Pressable label={tierLabel(key)} onTap={onSelect ? () => onSelect(key) : undefined} style={{ flex: 1 }}>
              <PlanCardFrame on={on}>
                <Text style={{ ...hand, fontSize: 27, lineHeight: 29.7, color: p.ink }}>{tierLabel(key)}</Text>
                {price && (
                  <Text
                    style={{ fontSize: 22, lineHeight: 28.6, letterSpacing: -0.5, fontWeight: '700', color: p.ink }}
                  >
                    {price(plan) ?? '…'}
                  </Text>
                )}
                <View style={{ flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 4 }}>
                  {price && <Text style={{ fontSize: 14, lineHeight: 20, color: p.muted }}>a month</Text>}
                  {key === mine && (
                    <Text
                      style={{
                        color: p.link,
                        fontSize: 13,
                        lineHeight: 18.6,
                        fontWeight: '600',
                        marginTop: price ? 0 : 6,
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
    <PlanPanel>
      {rows.map(row => (
        <View
          key={row.key}
          style={{ flexDirection: 'row', alignItems: 'center', height: row.key === 'header' ? 44 : 37 }}
        >
          {row.key !== 'header' && (
            <View
              style={{ position: 'absolute', top: 0, left: 0, right: 0, height: 0.5, backgroundColor: p.separator }}
            />
          )}
          <Text
            style={{
              flex: 1,
              paddingLeft: 14,
              color: p.ink,
              fontWeight: why === row.key ? '700' : '400',
              fontSize: 15,
              lineHeight: 18,
            }}
          >
            {row.label}
          </Text>
          {row.values.map((value, i) => (
            <View
              key={plans[i].key ?? i}
              style={{
                width: plans.length < 3 ? 86 : i === plans.length - 1 ? 76 : 60,
                height: '100%',
                alignItems: 'center',
                justifyContent: 'center',
                backgroundColor: plans[i].key === lit ? alpha(p.pop, 0.42) : undefined,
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
                    fontSize: row.key === 'header' ? 14 : 15,
                  }}
                >
                  {value === false ? '–' : value}
                </Text>
              )}
            </View>
          ))}
        </View>
      ))}
    </PlanPanel>
  );
}
/** A raised card. Flutter draws its shadow under the see-through paper too, so the middle is a little darker. */
export function PlanPanel({ children, style }: { children: ReactNode; style?: StyleProp<ViewStyle> }) {
  const p = usePaper(),
    { card } = useSheetInk();
  const shade = p.dark ? '#00000099' : '#14304a38';
  return (
    <View style={{ borderRadius: 22, boxShadow: card }}>
      <View style={{ borderRadius: 22, overflow: 'hidden' }}>
        <View
          pointerEvents="none"
          style={[
            StyleSheet.absoluteFill,
            { margin: 16, backgroundColor: shade, boxShadow: `0px ${p.dark ? 6 : 5}px 16px 8px ${shade}` },
          ]}
        />
        <View style={[{ backgroundColor: p.fill }, style]}>{children}</View>
      </View>
    </View>
  );
}
export function PlanFact({
  icon,
  title,
  subtitle,
}: {
  icon: 'clockRound' | 'snowRound' | 'taskRound';
  title: string;
  subtitle?: string;
}) {
  const p = usePaper();
  return (
    <View
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        gap: 12,
        minHeight: 54,
        paddingHorizontal: 14,
        paddingVertical: 10,
      }}
    >
      <View
        style={{
          width: 32,
          height: 32,
          borderRadius: 10,
          alignItems: 'center',
          justifyContent: 'center',
          backgroundColor: p.dark ? '#215078' : '#d4efff',
        }}
      >
        <Icon name={icon} size={20} color={p.link} />
      </View>
      <View style={{ flex: 1 }}>
        <Text style={{ fontSize: 17, lineHeight: 22.1, color: p.ink, fontWeight: '500' }}>{title}</Text>
        {subtitle && <Text style={{ fontSize: 14, lineHeight: 20, color: p.muted }}>{subtitle}</Text>}
      </View>
    </View>
  );
}
