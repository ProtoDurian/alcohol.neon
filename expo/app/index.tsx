import { Canvas, ImageSVG, useSVG } from '@shopify/react-native-skia';
import { Asset } from 'expo-asset';
import { BlurTargetView, BlurView } from 'expo-blur';
import { type ComponentRef, useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, Alert, Pressable, ScrollView, Text, useWindowDimensions, View } from 'react-native';
import Animated, {
  Easing,
  useAnimatedStyle,
  useReducedMotion,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Line, Path } from 'react-native-svg';
import { SignIn, useAuth } from '../src/auth/SignIn';
import { Controls, Gallery, useMeasure } from '../src/Measure';
import { Landing } from '../src/ui/Butterfly';
import { DaySheet, Faces } from '../src/ui/DaySheet';
import { PencilTick } from '../src/ui/PencilTick';
import { card, hand, Paper, usePaper } from '../src/ui/paper';
import { Branch, Wisp } from '../src/ui/Wisp';

const habits = [
  {
    name: 'Drink water',
    detail: 'A glass after waking up',
    streak: 12,
    art: require('../assets/water.svg'),
  },
  { name: 'Go for a walk', detail: '20 minutes', streak: 7, art: require('../assets/walk.svg') },
  { name: 'Read', detail: '10 pages', streak: 23, art: require('../assets/read.svg') },
  { name: 'Stretch', detail: '5 minutes', streak: 4, art: require('../assets/stretch.svg') },
  { name: 'Meditate', detail: 'Before bed', streak: 10, art: require('../assets/meditate.svg') },
  {
    name: 'Write in my journal',
    detail: 'One good thing',
    streak: 3,
    art: require('../assets/journal.svg'),
  },
  { name: 'Run', detail: '2 kilometres', streak: 5, art: require('../assets/run.svg') },
  { name: 'Sleep early', detail: 'By 10 pm', streak: 8, art: require('../assets/sleep.svg') },
];
const words = [
  'all done!',
  'one to go',
  'two to go',
  'three to go',
  'four to go',
  'five to go',
  'six to go',
  'seven to go',
  'eight to go',
];
const tabs = [
  { label: 'Today', path: 'M21 11A9 9 0 1 1 17 4 M7 11L11 15 22 4' },
  {
    label: 'Friends',
    path: 'M14 8A4 4 0 1 1 6 8A4 4 0 1 1 14 8 M2 21V19Q2 14 10 14T18 19V21 M16 5Q22 8 16 11 M18 14Q22 15 22 20',
  },
  { label: 'Me', path: 'M16 8A4 4 0 1 1 8 8A4 4 0 1 1 16 8 M4 21V19Q4 14 12 14T20 19V21' },
];
function HabitArt({ asset }: { asset: number }) {
  const svg = useSVG(Asset.fromModule(asset).uri || asset);
  return (
    <Canvas
      style={{ width: 52, height: 52, borderRadius: 12, overflow: 'hidden' }}
      importantForAccessibility="no-hide-descendants"
    >
      <ImageSVG svg={svg} x={0} y={0} width={52} height={52} />
    </Canvas>
  );
}
const pieces = Array.from({ length: 28 }, (_, i) => i);
function Confetti() {
  const progress = useSharedValue(1);
  useEffect(() => {
    progress.value = 0;
    progress.value = withTiming(1, { duration: 1400, easing: Easing.linear });
  }, [progress]);
  return (
    <View
      pointerEvents="none"
      style={{ position: 'absolute', right: 66, top: 147 }}
      importantForAccessibility="no-hide-descendants"
    >
      {pieces.map(id => (
        <Piece key={id} i={id} progress={progress} />
      ))}
    </View>
  );
}
function Piece({ i, progress }: { i: number; progress: ReturnType<typeof useSharedValue<number>> }) {
  const angle = -Math.PI / 2 + Math.sin(i * 23) * 1.2;
  const speed = 150 + ((i * 37) % 170);
  const style = useAnimatedStyle(() => {
    const t = progress.value,
      rise = (1 - (1 - t) ** 3) * speed;
    return {
      opacity: Math.min(1, (1 - t) / 0.3),
      transform: [
        { translateX: Math.cos(angle) * rise },
        { translateY: Math.sin(angle) * rise + 150 * t * t },
        { rotate: `${t * (4 + (i % 5))}rad` },
      ],
    };
  });
  return (
    <Animated.View
      style={[
        {
          position: 'absolute',
          width: 8,
          height: 4.5,
          borderRadius: 1.5,
          backgroundColor: ['#f59460', '#e9c342', '#3ea2b7', '#a684e8'][i % 4],
        },
        style,
      ]}
    />
  );
}
function Header({
  left,
  still,
  open,
}: {
  left: number;
  still: boolean;
  open: (page: 'day' | 'visit' | 'circle') => void;
}) {
  const p = usePaper();
  const { width } = useWindowDimensions();
  const wispLeft = -27 + (width - 390) / 2;
  const sign = {
    backgroundColor: left ? p.glass : p.pop,
    borderRadius: 13,
    alignItems: 'center',
    justifyContent: 'center',
    ...card,
  } as const;
  return (
    <>
      <View
        style={{
          flexDirection: 'row',
          alignItems: 'center',
          justifyContent: 'space-between',
          paddingHorizontal: 20,
          height: 44,
          marginTop: 6,
        }}
      >
        <Text accessibilityRole="header" style={{ fontSize: 32, fontWeight: '700', color: p.text }}>
          Today
        </Text>
        <Faces open={() => open('circle')} />
      </View>
      <View style={{ height: 176 }}>
        <View style={{ position: 'absolute', top: -6 }} pointerEvents="none">
          <Branch width={width} left={wispLeft} stageWidth={284} />
        </View>
        <View style={{ position: 'absolute', top: -6, left: wispLeft }} pointerEvents="none">
          <Wisp pose="hanging" clip={left ? 'swing' : 'nap'} width={284} still={still} separateBranch decorative />
        </View>
        <View
          style={{ position: 'absolute', top: 27, right: 14 }}
          pointerEvents="none"
          importantForAccessibility="no-hide-descendants"
        >
          <Svg width={124} height={112} stroke={p.dash} strokeWidth={2}>
            <Line x1={22} y1={0} x2={20} y2={36} />
            <Line x1={102} y1={0} x2={104} y2={36} />
            <Line x1={34} y1={90} x2={34} y2={112} />
            <Line x1={90} y1={90} x2={90} y2={112} />
          </Svg>
        </View>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Visit streak, day 40"
          accessibilityHint="Opens your visit streak"
          onPress={() => open('visit')}
          style={[
            sign,
            {
              position: 'absolute',
              right: 14,
              top: 60,
              width: 124,
              height: 58,
              transform: [{ rotate: '1.5deg' }],
            },
          ]}
        >
          <Text numberOfLines={1} adjustsFontSizeToFit style={[hand, { fontSize: 34, color: p.text }]}>
            Day 40
          </Text>
        </Pressable>
        <Pressable
          accessibilityRole="button"
          accessibilityHint="Opens your day"
          accessibilityLabel={left ? `${left} habit${left === 1 ? '' : 's'} left today` : 'All done today'}
          onPress={() => open('day')}
          hitSlop={5}
          style={[
            sign,
            {
              position: 'absolute',
              right: 22,
              top: 130,
              width: 106,
              height: 34,
              transform: [{ rotate: '-1.5deg' }],
            },
          ]}
        >
          <Text numberOfLines={1} adjustsFontSizeToFit style={[hand, { fontSize: 22, color: p.text }]}>
            {words[left]}
          </Text>
        </Pressable>
        <Landing width={width} still={still} />
        {!left && !still && <Confetti />}
      </View>
    </>
  );
}

export default function Home() {
  const login = useAuth();
  if (login.state.status !== 'signedIn') return <SignIn login={login} />;
  return <Today name={login.state.name} signOut={() => void login.auth.signOut()} timings={login.timings} />;
}

function Today({ name, signOut, timings }: { name: string; signOut: () => void; timings: string[] }) {
  const p = usePaper();
  const insets = useSafeAreaInsets();
  const { width, fontScale } = useWindowDimensions();
  const below = width < 360 || fontScale >= 1.3;
  const [still, setStill] = useState(useReducedMotion());
  const [checked, setChecked] = useState(['Drink water', 'Go for a walk', 'Read']);
  const [sheet, setSheet] = useState<'day' | 'circle' | 'visit' | null>(null);
  const target = useRef<ComponentRef<typeof View>>(null);
  const scroll = useRef<ComponentRef<typeof ScrollView>>(null);
  useEffect(() => {
    const subscription = AccessibilityInfo.addEventListener('reduceMotionChanged', setStill);
    return () => subscription.remove();
  }, []);
  const content = useRef(0),
    viewport = useRef(0),
    extent = useRef(0);
  const run = useMeasure({
    scroll,
    extent,
    reset: () => setChecked(habits.slice(0, 3).map(h => h.name)),
    tick: done => setChecked(habits.slice(0, done ? 4 : 3).map(h => h.name)),
    sheet: open => setSheet(open ? 'day' : null),
  });
  const toggle = (name: string) => {
    if (checked.includes(name)) {
      Alert.alert(`Mark “${name}” as not done?`, undefined, [
        { text: 'Cancel', style: 'cancel' },
        { text: 'Undo', onPress: () => setChecked(prev => prev.filter(n => n !== name)) },
      ]);
    } else setChecked(prev => (prev.includes(name) ? prev : [...prev, name]));
  };
  return (
    <View style={{ flex: 1 }}>
      <BlurTargetView ref={target} style={{ flex: 1 }} pointerEvents={run.step >= 0 ? 'none' : 'auto'}>
        <Paper />
        <ScrollView
          ref={scroll}
          scrollEnabled={run.step < 0}
          onContentSizeChange={(_, height) => {
            content.current = height;
            extent.current = Math.max(0, height - viewport.current);
          }}
          onLayout={e => {
            viewport.current = e.nativeEvent.layout.height;
            extent.current = Math.max(0, content.current - viewport.current);
            run.firstScreen();
          }}
          contentContainerStyle={{ paddingTop: insets.top, paddingBottom: insets.bottom + 72 }}
        >
          <View
            style={{
              flexDirection: 'row',
              paddingHorizontal: 20,
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: 12,
            }}
          >
            <Text numberOfLines={1} style={{ color: p.text, fontSize: 18, flex: 1 }}>
              {name}
            </Text>
            <Pressable accessibilityRole="button" onPress={signOut} style={{ paddingVertical: 12 }}>
              <Text style={{ color: p.accent, fontWeight: '600' }}>Sign out</Text>
            </Pressable>
          </View>
          <Header left={habits.length - checked.length} still={still} open={setSheet} />
          <View style={{ paddingHorizontal: 18 }}>
            {habits.map(h => {
              const done = checked.includes(h.name);
              const streak = (
                <Text
                  accessibilityLabel={`${h.streak} day streak`}
                  style={{ fontWeight: '600', fontSize: 14, color: p.muted }}
                >
                  🔥 {h.streak}
                </Text>
              );
              return (
                <View
                  key={h.name}
                  style={{
                    flexDirection: 'row',
                    gap: 12,
                    minHeight: below ? 88 : 76,
                    paddingVertical: 12,
                    alignItems: 'center',
                  }}
                >
                  <HabitArt asset={h.art} />
                  <View style={{ flex: 1, gap: 3 }}>
                    <Text
                      style={{
                        fontWeight: '600',
                        fontSize: 16,
                        letterSpacing: -0.25,
                        color: done ? p.muted : p.text,
                      }}
                    >
                      {h.name}
                    </Text>
                    <Text style={{ fontSize: 13, color: p.muted }}>{h.detail}</Text>
                    {below && streak}
                  </View>
                  {!below && streak}
                  <PencilTick name={h.name} done={done} still={still} dark={p.dark} onPress={() => toggle(h.name)} />
                </View>
              );
            })}
          </View>
          {run.step < 0 && <Controls run={run} timings={timings} />}
        </ScrollView>
        {run.step >= 0 && run.step < 12 && <Gallery step={run.step} still={still} />}
      </BlurTargetView>
      <BlurView
        pointerEvents={run.step >= 0 ? 'none' : 'auto'}
        blurTarget={target}
        blurMethod="dimezisBlurView"
        tint={p.dark ? 'dark' : 'light'}
        intensity={96}
        style={{
          position: 'absolute',
          bottom: 0,
          left: 0,
          right: 0,
          flexDirection: 'row',
          paddingBottom: insets.bottom,
          borderTopWidth: 0.5,
          borderColor: p.dash,
        }}
      >
        {tabs.map((tab, i) => {
          const color = i === 0 ? p.accent : p.muted;
          return (
            <Pressable
              key={tab.label}
              accessibilityRole="tab"
              accessibilityState={{ selected: i === 0 }}
              accessibilityLabel={tab.label}
              onPress={() => {
                if (i === 0) scroll.current?.scrollTo({ y: 0, animated: !still });
                else setSheet(i === 1 ? 'circle' : 'visit');
              }}
              style={{
                flex: 1,
                minHeight: 56,
                alignItems: 'center',
                justifyContent: 'center',
                gap: 2,
              }}
            >
              <Svg
                width={24}
                height={24}
                stroke={color}
                fill="none"
                strokeWidth={2}
                strokeLinecap="round"
                strokeLinejoin="round"
              >
                <Path d={tab.path} />
              </Svg>
              <Text style={{ color, fontSize: 11, fontWeight: i === 0 ? '600' : '400' }}>{tab.label}</Text>
            </Pressable>
          );
        })}
      </BlurView>
      {sheet && (
        <DaySheet
          target={target}
          page={sheet}
          done={checked.length}
          total={habits.length}
          still={still}
          close={() => setSheet(null)}
        />
      )}
    </View>
  );
}
