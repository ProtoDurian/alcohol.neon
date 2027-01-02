import { Fragment, type ReactNode, useState } from 'react';
import { Platform, Pressable, StyleSheet, Text, type TextProps, View, type ViewStyle } from 'react-native';
import Animated, { Easing, type SharedValue, useAnimatedStyle } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Defs, Ellipse, Path, RadialGradient, Stop } from 'react-native-svg';
import { dip } from './Butterfly';
import { Grain, usePaper } from './paper';

/** The shades only the paper sheets use: lib/features/dashboard/day_sheet.dart, SheetInk. */
export function useSheetInk() {
  const p = usePaper();
  return p.dark
    ? {
        muted: '#ddd3c8',
        sep: '#ffffff29',
        rim: '#ffffff26',
        flat: '#2d2d3e',
        under: '#454558',
        edge: '#20202e',
        card: '0px 1px 3px #00000045, 0px 6px 16px -8px #00000099',
        low: '0px 2px 4px #00000080, 0px 6px 14px -5px #000000b3',
        lift: '0px 2px 4px #00000099, 0px 12px 24px -8px #000000cc, 0px 0px 26px -2px #b3e3ff2e',
      }
    : {
        muted: '#6f5747',
        sep: '#3c3c4333',
        rim: '#ffffff',
        flat: '#f3e8d4',
        under: '#f1e6d0',
        edge: '#dccfb6',
        card: '0px 1px 3px #14304a14, 0px 5px 16px -8px #14304a38',
        low: '0px 2px 4px #14304a24, 0px 5px 12px -5px #14304a52',
        lift: '0px 2px 4px #14304a26, 0px 10px 24px -10px #14304a80, 0px 6px 12px -4px #14304a2e',
      };
}

/** Wisp's handwriting, with `gap` added to each space. Its spaces are narrower; React Native has no word spacing, so each space is its own text. */
export function Hand({
  size,
  gap = -0.17 * size,
  color,
  children,
  style,
  ...more
}: { size: number; gap?: number; color?: string; children: string } & TextProps) {
  const p = usePaper();
  return (
    <Text
      numberOfLines={1}
      {...more}
      style={[{ fontFamily: 'Gaegu-Bold', fontSize: size, lineHeight: size * 1.08, color: color ?? p.ink }, style]}
    >
      {children.split(' ').map((word, i) => (
        // biome-ignore lint/suspicious/noArrayIndexKey: words have no other name and never move
        <Fragment key={i}>
          {i > 0 && <Text style={{ letterSpacing: gap }}> </Text>}
          {word}
        </Fragment>
      ))}
    </Text>
  );
}

function DashedOutline({ radius }: { radius: ViewStyle }) {
  const p = usePaper();
  const [size, setSize] = useState({ width: 0, height: 0 });
  const right = size.width - 0.75;
  const bottom = size.height - 0.75;
  const r = Number(radius.borderRadius) - 0.75;
  const fold = Number(radius.borderBottomRightRadius ?? radius.borderRadius) - 0.75;
  return (
    <View
      pointerEvents="none"
      style={StyleSheet.absoluteFill}
      onLayout={({ nativeEvent }) => setSize(nativeEvent.layout)}
    >
      {size.width > 0 && (
        <Svg width={size.width} height={size.height}>
          <Path
            d={`M${r + 0.75} 0.75 H${right - r} A${r} ${r} 0 0 1 ${right} ${r + 0.75}
              V${bottom - fold} A${fold} ${fold} 0 0 1 ${right - fold} ${bottom}
              H${r + 0.75} A${r} ${r} 0 0 1 0.75 ${bottom - r}
              V${r + 0.75} A${r} ${r} 0 0 1 ${r + 0.75} 0.75 Z`}
            fill="none"
            stroke={p.dash}
            strokeWidth={1.5}
            strokeDasharray={[4.5, 3]}
          />
        </Svg>
      )}
    </View>
  );
}

/** A piece of paper: fill, shadow, faint grain and a light rim on top; or a dashed outline. */
export function Sheet({
  radius,
  color,
  shadow,
  grain,
  dashed,
  under,
  style,
  children,
}: {
  radius: ViewStyle;
  color?: string;
  shadow?: 'card' | 'low' | 'lift';
  grain?: boolean;
  dashed?: boolean;
  /** Over the paper and under the words. */
  under?: ReactNode;
  style?: ViewStyle;
  children?: ReactNode;
}) {
  const ink = useSheetInk();
  return (
    <View style={[radius, { backgroundColor: color, boxShadow: shadow && ink[shadow] }, style]}>
      {(grain || under) && (
        <View pointerEvents="none" style={[StyleSheet.absoluteFill, radius, { overflow: 'hidden' }]}>
          {grain && <Grain opacity={0.4} />}
          {under}
        </View>
      )}
      {children}
      {dashed ? (
        <DashedOutline radius={radius} />
      ) : (
        <View
          pointerEvents="none"
          style={[StyleSheet.absoluteFill, radius, { borderTopWidth: 1, borderTopColor: ink.rim }]}
        />
      )}
    </View>
  );
}

/** The paper of a whole sheet: a warm glow low on the left, a cool one top right. */
export function SheetSky({ below = 0 }: { below?: number }) {
  const p = usePaper();
  const top = { borderTopLeftRadius: 28, borderTopRightRadius: 28 };
  const glow = (id: string, color: string) => (
    <RadialGradient id={id}>
      <Stop offset="0" stopColor={color} />
      <Stop offset="1" stopColor={color} stopOpacity={0} />
    </RadialGradient>
  );
  return (
    <View
      pointerEvents="none"
      style={[StyleSheet.absoluteFill, top, { bottom: -below, overflow: 'hidden', backgroundColor: p.background }]}
    >
      <Svg style={StyleSheet.absoluteFill} width="100%" height="100%">
        <Defs>
          {glow('warm', p.warmGlow)}
          {glow('cool', p.coolGlow)}
        </Defs>
        <Ellipse cx="0" cy="88%" rx={300} ry={300} fill="url(#warm)" />
        <Ellipse cx="100%" cy="6%" rx={330} ry={300} fill="url(#cool)" />
      </Svg>
      <Grain opacity={1} />
    </View>
  );
}

/**
 * The room under a sheet's content: at least `least`, and clear of the phone's own bar. An iPhone adds the bar's height
 * to a sheet by itself; the sky then reaches `below` the content.
 */
export function useSheetBottom(least: number) {
  const { bottom } = useSafeAreaInsets();
  const below = Platform.OS === 'ios' ? bottom : 0;
  return { bottom: bottom - below, pad: Math.max(least, bottom + 8) - below, below };
}

export function PopButton({ label, onPress }: { label: string; onPress: () => void }) {
  const p = usePaper();
  return (
    <Pressable accessibilityRole="button" onPress={onPress} hitSlop={4}>
      <Sheet
        radius={{ borderRadius: 10 }}
        color={p.pop}
        shadow="low"
        style={{ height: 36, paddingHorizontal: 12, justifyContent: 'center' }}
      >
        <Text style={{ fontSize: 15, fontWeight: '600', color: p.ink }}>{label}</Text>
      </Sheet>
    </Pressable>
  );
}

export function Fill({ percent, side = false }: { percent: number; side?: boolean }) {
  const p = usePaper(),
    y = 100 - percent;
  if (percent <= 0) return null;
  const path = side
    ? `M0 0 H${percent - 1} C${percent + 2} 22 ${percent - 3} 45 ${percent} 62 C${percent + 3} 79 ${percent + 2} 88 ${percent - 1} 100 H0Z`
    : `M0 ${y + 2} C22 ${y - 5} 40 ${y + 6} 60 ${y} C80 ${y - 6} 88 ${y - 3} 100 ${y + 2} V100 H0Z`;
  return (
    <Svg
      style={{ position: 'absolute', top: 0, left: 0 }}
      width="100%"
      height="100%"
      viewBox="0 0 100 100"
      preserveAspectRatio="none"
    >
      <Path d={percent >= 100 ? 'M0 0H100V100H0Z' : path} fill={p.pop} />
    </Svg>
  );
}
export function HandTick({ size }: { size: number }) {
  const p = usePaper();
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      <Path
        d="M4 13.5 C6 14.7 7.5 16.5 8.6 18.8 C11 12.5 14.5 8 20.5 4.5"
        strokeWidth={3}
        stroke={p.accent}
        strokeLinecap="round"
        strokeLinejoin="round"
        fill="none"
      />
    </Svg>
  );
}

const leaf = { borderRadius: 4, borderBottomRightRadius: 11 };
export function CardDay({
  name,
  clock,
  state,
  today,
  hop,
  place,
}: {
  name: string;
  clock: SharedValue<number>;
  state?: 'perfect' | 'pending' | 'notPerfect' | 'rest';
  today: boolean;
  hop?: number;
  place: (x: number, y: number) => void;
}) {
  const p = usePaper(),
    ink = useSheetInk();
  const perfect = state === 'perfect';
  const open = !state || state === 'rest' || (state === 'pending' && !today);
  const head = today ? p.accent : state === 'notPerfect' ? ink.flat : perfect ? p.pop : 'transparent';
  const motion = useAnimatedStyle(() => {
    const ms = clock.value;
    const t = hop === undefined ? 0 : Math.min(1, Math.max(0, (ms - 3500 - hop * 75) / 320));
    const jump = -7 * (1 - Math.abs(2 * Easing.bezierFn(0.42, 0, 0.58, 1)(t) - 1));
    return {
      transform: [
        { translateY: today ? dip(ms, [0, 6, -3, 0]) : jump },
        { rotate: `${today ? dip(ms, [-3, -8, 0, -3]) : 0}deg` },
      ],
    };
  });
  const label = perfect
    ? 'perfect'
    : state === 'notPerfect'
      ? 'not perfect'
      : state === 'rest'
        ? 'nothing scheduled'
        : today
          ? 'still open'
          : 'not yet';
  return (
    <Animated.View
      accessible={!!state}
      accessibilityLabel={`${name}${today ? ', today' : ''}, ${label}`}
      onLayout={e => {
        if (today) {
          const { x, y } = e.nativeEvent.layout;
          place(x + (perfect ? 22 : 19), y + (perfect ? -17 : 18));
        }
      }}
      style={[{ width: today ? 47 : 43, maxWidth: today ? '15%' : '14%', height: today ? 64 : 55 }, motion]}
    >
      <Sheet
        radius={leaf}
        color={open ? undefined : p.glass}
        shadow={open ? undefined : today ? 'lift' : 'low'}
        dashed={open}
        style={{ flex: 1 }}
      >
        <View style={{ alignItems: 'center' }}>
          {state && (
            <View
              style={{
                height: today ? 22 : 19,
                alignSelf: 'stretch',
                alignItems: 'center',
                justifyContent: 'center',
                borderTopLeftRadius: 4,
                borderTopRightRadius: 4,
                backgroundColor: head,
              }}
            >
              <Text
                style={{
                  fontWeight: '600',
                  fontSize: 13,
                  lineHeight: 14,
                  color: today ? p.onAccent : perfect ? p.ink : ink.muted,
                }}
              >
                {name[0]}
              </Text>
            </View>
          )}
          {perfect ? (
            <View style={{ marginTop: 4 }}>
              <HandTick size={26} />
            </View>
          ) : (
            <Text style={{ color: ink.muted, fontSize: 26, lineHeight: 30 }}>
              {state === 'notPerfect' ? '–' : state === 'rest' ? '·' : ''}
            </Text>
          )}
        </View>
      </Sheet>
      {today && (
        <View
          pointerEvents="none"
          style={[StyleSheet.absoluteFill, leaf, { borderWidth: 2.5, borderColor: p.accent }]}
        />
      )}
    </Animated.View>
  );
}
