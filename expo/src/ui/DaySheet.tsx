import { BlurView } from 'expo-blur';
import { type ComponentRef, type RefObject, useEffect, useState } from 'react';
import { Pressable, ScrollView, Text, View } from 'react-native';
import Animated, {
  Easing,
  FadeIn,
  FadeOut,
  type SharedValue,
  SlideInDown,
  SlideOutDown,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Path, Circle as Ring } from 'react-native-svg';
import { dip, SheetFlight } from './Butterfly';
import { card, hand, Paper, usePaper } from './paper';
import { Puppet } from './Wisp';

const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const friends = [
  { name: 'Maya', percent: 75 },
  { name: 'Kai', percent: 50 },
  { name: 'Jo', percent: 100 },
];
export function Faces({ open }: { open: () => void }) {
  const p = usePaper();
  const ordered = [...friends].sort((a, b) => b.percent - a.percent);
  const label = ordered.map(f => `${f.name}, ${f.percent} percent done today`).join(', ');
  return (
    <Pressable
      onPress={open}
      accessibilityRole="button"
      accessibilityLabel={`Your circle, 3 friends. ${label}`}
      style={{ flexDirection: 'row', gap: 3, padding: 8 }}
    >
      {ordered.map(f => (
        <View
          key={f.name}
          style={{
            width: 26,
            height: 26,
            borderRadius: 13,

            backgroundColor: f.percent === 100 ? p.pop : p.glass,
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          <Svg width={26} height={26} style={{ position: 'absolute', top: 0, left: 0 }}>
            <Ring cx={13} cy={13} r={11.75} stroke={p.accent} strokeOpacity={0.35} strokeWidth={2.5} fill="none" />
            <Ring
              cx={13}
              cy={13}
              r={11.75}
              stroke={p.accent}
              strokeWidth={2.5}
              strokeDasharray={[(73.83 * f.percent) / 100, 73.83]}
              rotation={-90}
              origin="13,13"
              strokeLinecap="round"
              fill="none"
            />
          </Svg>
          <Text style={{ fontSize: 11, fontWeight: '700', color: p.ink }}>{f.name[0]}</Text>
        </View>
      ))}
    </Pressable>
  );
}

type Props = {
  page: 'day' | 'circle' | 'visit';
  done: number;
  total: number;
  still: boolean;
  close: () => void;
  target: RefObject<ComponentRef<typeof View> | null>;
};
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
    const jump = -7 * (1 - Math.abs(2 * Easing.inOut(Easing.ease)(t) - 1));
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
function Circle() {
  const p = usePaper();
  return (
    <View
      style={[
        card,
        {
          backgroundColor: p.glass,
          borderRadius: 22,
          borderTopLeftRadius: 5,
          borderBottomLeftRadius: 5,
          padding: 14,
          marginTop: 15,
        },
      ]}
    >
      <Text style={[hand, { color: p.ink, fontSize: 27 }]}>Your circle today</Text>
      <View style={{ flexDirection: 'row', gap: 10, marginTop: 9 }}>
        {friends.map(f => (
          <View
            key={f.name}
            accessible
            accessibilityLabel={`${f.name}, ${f.percent} percent done today`}
            style={[card, { flex: 1, backgroundColor: p.background, borderRadius: 18 }]}
          >
            <View
              style={{
                padding: 11,
                borderRadius: 18,
                overflow: 'hidden',
                height: 96,
                justifyContent: 'space-between',
              }}
            >
              <Fill percent={f.percent} />
              <Text style={{ color: p.ink, fontWeight: '600', fontSize: 16 }}>{f.name}</Text>
              <Text style={[hand, { color: p.ink, fontSize: 26 }]}>
                {f.percent === 100 ? 'Done ✓' : `${f.percent}%`}
              </Text>
            </View>
          </View>
        ))}
      </View>
    </View>
  );
}
export function DaySheet({ page, done, total, still, close, target }: Props) {
  const p = usePaper(),
    bottom = useSafeAreaInsets().bottom,
    all = done === total;
  const title = page === 'visit' ? 'Visit streak' : page === 'circle' ? 'Your circle' : 'Your day';
  const clock = useSharedValue(still ? 12000 : 0);
  const [row, setRow] = useState({ x: 0, y: 0, width: 0 });
  const [cardPos, setCardPos] = useState({ x: 0, y: 0 });
  const [busy, setBusy] = useState(!still && page === 'day');
  useEffect(() => {
    if (still || page !== 'day') {
      clock.value = 12000;
      setBusy(false);
      return;
    }
    clock.value = 0;
    clock.value = withTiming(11000, { duration: 11000, easing: Easing.linear });
    const timer = setTimeout(() => setBusy(false), 3700);
    return () => clearTimeout(timer);
  }, [clock, still, page]);
  return (
    <Animated.View
      entering={still ? undefined : FadeIn.duration(250)}
      exiting={still ? undefined : FadeOut.duration(200)}
      style={{ position: 'absolute', inset: 0, justifyContent: 'flex-end' }}
      accessibilityViewIsModal
    >
      <BlurView
        blurTarget={target}
        blurMethod="dimezisBlurView"
        tint={p.dark ? 'dark' : 'light'}
        intensity={96}
        style={{ position: 'absolute', inset: 0 }}
      />
      <Pressable
        style={{ flex: 1, backgroundColor: '#14304a55' }}
        onPress={close}
        accessibilityRole="button"
        accessibilityLabel="Close"
      />
      <Animated.View
        entering={still ? undefined : SlideInDown.duration(250)}
        exiting={still ? undefined : SlideOutDown.duration(200)}
        style={{
          maxHeight: '85%',
          borderTopLeftRadius: 28,
          borderTopRightRadius: 28,
          overflow: 'hidden',
        }}
      >
        <Paper />
        <ScrollView contentContainerStyle={{ padding: 16, paddingBottom: Math.max(30, bottom + 8) }}>
          <View
            style={{
              width: 32,
              height: 4,
              borderRadius: 2,
              backgroundColor: p.dash,
              alignSelf: 'center',
            }}
          />
          <View style={{ height: 84, justifyContent: 'flex-end' }}>
            <View style={{ position: 'absolute', right: 6, top: -10 }}>
              {page === 'visit' ? (
                <Puppet pose="sitting" clip="wave" width={110} decorative still={still} />
              ) : (
                <Puppet pose="crawling" clip="rest" width={184} decorative still={still || busy} />
              )}
            </View>
            <Text accessibilityRole="header" style={[hand, { fontSize: 33, color: p.ink }]}>
              {title}
            </Text>
          </View>
          {page === 'visit' ? (
            <View style={[card, { borderRadius: 22, padding: 18, backgroundColor: p.glass }]}>
              <Text style={[hand, { fontSize: 36, color: p.ink }]}>Day 40</Text>
              <Text style={{ color: p.muted, fontSize: 16 }}>40 days in a row</Text>
            </View>
          ) : (
            <>
              {page === 'day' && (
                <>
                  <View
                    accessible
                    accessibilityLabel={`You, ${done} of ${total} done today`}
                    style={[card, { backgroundColor: p.glass, borderRadius: 22 }]}
                  >
                    <View style={{ borderRadius: 22, overflow: 'hidden', padding: 18, minHeight: 96 }}>
                      <Fill percent={Math.round((100 * done) / total)} side />
                      <Text style={[hand, { fontSize: 36, color: p.ink }]}>
                        {all ? 'All done!' : `${done} of ${total} done`}
                      </Text>
                      <Text style={{ fontSize: 16, color: p.ink }}>
                        {all ? 'Rest up. See you tomorrow.' : `${total - done} to go today`}
                      </Text>
                    </View>
                  </View>
                  <View
                    style={{
                      flexDirection: 'row',
                      alignItems: 'center',
                      justifyContent: 'space-between',
                      marginTop: 17,
                    }}
                  >
                    <Text style={[hand, { fontSize: 27, color: p.ink }]}>{all ? 3 : 2} perfect days</Text>
                    <Text
                      style={{
                        backgroundColor: p.pop,
                        color: p.ink,
                        fontWeight: '600',
                        padding: 6,
                        borderRadius: 9,
                      }}
                    >
                      ❄ 1 of 3 freezes
                    </Text>
                  </View>
                  <View
                    style={{
                      flexDirection: 'row',
                      justifyContent: 'space-between',
                      alignItems: 'flex-end',
                      marginVertical: 9,
                    }}
                    onLayout={e => {
                      const { x, y, width } = e.nativeEvent.layout;
                      setRow({ width: width + 32, x, y });
                    }}
                  >
                    {days.map((name, index) => (
                      <CardDay
                        key={name}
                        name={name}
                        clock={clock}
                        today={index === 2}
                        state={index < 2 || (index === 2 && all) ? 'perfect' : 'pending'}
                        place={(x, y) => setCardPos({ x, y })}
                      />
                    ))}
                  </View>
                  <Text style={{ fontSize: 16, color: p.muted }}>
                    {all
                      ? 'Day complete. 3 perfect days so far, 4 more to earn a freeze.'
                      : 'Finish today for number 3.'}
                  </Text>
                </>
              )}
              <Circle />
            </>
          )}
          {page === 'day' && row.width > 0 && (
            <SheetFlight clock={clock} width={row.width} x={row.x + cardPos.x} y={row.y + cardPos.y} />
          )}
        </ScrollView>
      </Animated.View>
    </Animated.View>
  );
}
