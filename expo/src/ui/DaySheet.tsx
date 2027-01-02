import { Text, View } from 'react-native';
import Animated, { Easing, type SharedValue, useAnimatedStyle } from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import { dip } from './Butterfly';
import { hand, usePaper } from './paper';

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
      <Path d={percent === 100 ? 'M0 0H100V100H0Z' : path} fill={p.pop} />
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
  const p = usePaper();
  const perfect = state === 'perfect';
  const open = !state || state === 'rest' || (state === 'pending' && !today);
  const muted = p.dark ? '#ddd3c8' : '#6f5747';
  const head = today
    ? p.accent
    : state === 'notPerfect'
      ? p.dark
        ? '#2d2d3e'
        : '#f3e8d4'
      : perfect
        ? p.pop
        : 'transparent';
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
      style={[
        {
          width: today ? 47 : 43,
          maxWidth: today ? '15%' : '14%',
          height: today ? 64 : 55,
          borderRadius: 4,
          borderBottomRightRadius: 11,
          borderColor: open ? p.dash : p.dark ? '#ffffff26' : '#ffffff',
          borderWidth: 1,
          borderStyle: open ? 'dashed' : 'solid',
          backgroundColor: open ? 'transparent' : p.glass,
          elevation: open ? 0 : today ? 4 : 2,
          alignItems: 'center',
        },
        motion,
      ]}
    >
      {state && (
        <Text
          style={{
            fontWeight: '600',
            fontSize: 13,
            textAlign: 'center',
            textAlignVertical: 'center',
            height: today ? 22 : 19,
            width: '100%',
            borderTopLeftRadius: 4,
            borderTopRightRadius: 4,
            color: today ? p.onAccent : perfect ? p.ink : muted,
            backgroundColor: head,
          }}
        >
          {name[0]}
        </Text>
      )}
      {perfect ? (
        <View style={{ marginTop: 4 }}>
          <HandTick size={26} />
        </View>
      ) : (
        <Text style={{ ...hand, color: muted, fontSize: 26 }}>
          {state === 'notPerfect' ? '–' : state === 'rest' ? '·' : ''}
        </Text>
      )}
    </Animated.View>
  );
}
