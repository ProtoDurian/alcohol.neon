import { Canvas, Circle, Group, LinearGradient, Path, Shadow, vec } from '@shopify/react-native-skia';
import { useEffect, useRef } from 'react';
import { Pressable } from 'react-native-gesture-handler';
import {
  cancelAnimation,
  Easing,
  interpolate,
  ReduceMotion,
  useDerivedValue,
  useSharedValue,
  withDelay,
  withRepeat,
  withTiming,
} from 'react-native-reanimated';
import { circles, wash } from '../pencilPaths';
import { useMotionEnabled } from './motion';

const mark = 'M4 13.5 C6 14.7 7.5 16.5 8.6 18.8 C11 12.5 14.5 8 20.5 4.5';
const ease = Easing.bezierFn(0.25, 0.1, 0.25, 1);
const growCurve = Easing.bezierFn(0.22, 1, 0.36, 1);
const drawCurve = Easing.bezierFn(0.33, 1, 0.68, 1);
const arc = 'M41.5 24 A17.5 17.5 0 0 1 23.489 41.493';

type Props = {
  id?: string | null;
  name: string;
  done: boolean;
  busy: boolean;
  still: boolean;
  dark: boolean;
  onPress: () => void;
};
export function PencilTick({ id, name, done, busy, still, dark, onPress }: Props) {
  const active = useMotionEnabled();
  const ink = useSharedValue(done ? 550 : 0);
  const wasDone = useRef(done);
  const press = useSharedValue(done || busy ? 1 : 0);
  const saving = useSharedValue(0);
  const spin = useSharedValue(0);
  useEffect(() => {
    if (!done || still) ink.value = done ? 550 : 0;
    else if (!wasDone.current) ink.value = withTiming(550, { duration: 550, easing: Easing.linear });
    wasDone.current = done;
  }, [done, still, ink]);
  useEffect(() => {
    press.value = still ? Number(done || busy) : withTiming(Number(done || busy), { duration: 120, easing: ease });
  }, [done, busy, still, press]);
  useEffect(() => {
    saving.value = busy ? withDelay(300, withTiming(1, { duration: 0 }), ReduceMotion.Never) : 0;
    return () => cancelAnimation(saving);
  }, [busy, saving]);
  useEffect(() => {
    spin.value =
      active && busy && !still
        ? withDelay(300, withRepeat(withTiming(1, { duration: 1000, easing: Easing.linear }), -1))
        : 0;
    return () => cancelAnimation(spin);
  }, [active, busy, still, spin]);
  const tick = useDerivedValue(() => drawCurve(Math.min(1, ink.value / 300)));
  const fill = useDerivedValue(() => ease(interpolate(ink.value, [120, 420], [0, 1], 'clamp')));
  const edge = useDerivedValue(() => ease(interpolate(ink.value, [300, 550], [0, 1], 'clamp')));
  const grow = useDerivedValue(() => [
    { scale: 0.3 + 0.7 * growCurve(interpolate(ink.value, [120, 500], [0, 1], 'clamp')) },
  ]);
  const transform = useDerivedValue(() => [{ translateY: press.value }, { scale: 1 - 0.03 * press.value }]);
  const shadow = useDerivedValue(() =>
    dark ? `rgba(0,0,0,${0.5 * (1 - press.value)})` : `rgba(20,48,74,${0.28 * (1 - press.value)})`,
  );
  const highlight = useDerivedValue(() => `rgba(255,255,255,${(dark ? 0.12 : 1) * (1 - press.value)})`);
  const shade = useDerivedValue(
    () => `rgba(${dark ? '0,0,0' : '20,48,74'},${(dark ? 0.14 : 0.05) * (1 - press.value)})`,
  );
  const inset = useDerivedValue(() => `rgba(${dark ? '0,0,0' : '20,48,74'},${(dark ? 0.24 : 0.09) * press.value})`);
  const washShade = useDerivedValue(() => `rgba(${dark ? '0,0,0' : '20,48,74'},${(dark ? 0.45 : 0.28) * fill.value})`);
  const hairline = useDerivedValue(() => `rgba(20,48,74,${0.12 * press.value})`);
  const fade = useDerivedValue(() => (saving.value ? 0.3 : 1));
  const turn = useDerivedValue(() => [{ rotate: 2 * Math.PI * spin.value }]);
  const line = dark ? '#85caff' : '#416078';
  const shape = circles[(id ?? '').split('').reduce((sum, c) => sum + c.charCodeAt(0), 0) % 3];
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={busy ? `Saving ${name}` : done ? `Done. Undo ${name}` : `Check in ${name}`}
      disabled={busy}
      onPress={onPress}
      onPressIn={() => {
        press.value = still ? 1 : withTiming(1, { duration: 120, easing: ease });
      }}
      onPressOut={() => {
        if (!done && !busy) press.value = still ? 0 : withTiming(0, { duration: 120, easing: ease });
      }}
    >
      <Canvas style={{ width: 48, height: 48 }} importantForAccessibility="no-hide-descendants">
        <Group origin={vec(24, 24)} transform={transform}>
          <Circle cx={24} cy={24} r={17.5}>
            <LinearGradient
              start={vec(24, 6)}
              end={vec(24, 42)}
              colors={dark ? ['#48485c', '#3f3f52'] : ['#fff', '#fffaee']}
            />
            <Shadow dx={0} dy={1.5} blur={1.5} color={shadow} />
            <Shadow dx={0} dy={0} blur={0.5} color={hairline} />
            <Shadow inner dx={0} dy={3} blur={0.75} color={highlight} />
            <Shadow inner dx={0} dy={-3} blur={2} color={shade} />
            <Shadow inner dx={0} dy={2} blur={1.25} color={inset} />
          </Circle>
          <Group origin={vec(24, 24)} transform={grow} opacity={fill}>
            <Path path={wash} color={dark ? '#215078' : '#b3e3ff'} />
          </Group>
          <Path path={wash} style="stroke" strokeWidth={1.6} color={dark ? '#3b77a6' : '#8fcbec'} opacity={edge} />
          <Circle cx={24} cy={24} r={17.5} color="transparent">
            <Shadow inner dx={0} dy={2.5} blur={1.5} color={washShade} />
          </Circle>
          <Group color={line} style="stroke" strokeCap="round" strokeJoin="round">
            <Group opacity={fade}>
              <Path path={shape[0]} strokeWidth={2.3} />
              <Path path={shape[1]} strokeWidth={1.1} opacity={0.55} />
            </Group>
            <Group origin={vec(24, 24)} transform={turn} opacity={saving}>
              <Path path={arc} strokeWidth={2.3} />
            </Group>
            <Group transform={[{ translateX: 10.5 }, { translateY: 3.5 }, { scale: 1.375 }]}>
              <Path path={mark} strokeWidth={3.1} end={tick} />
            </Group>
          </Group>
        </Group>
      </Canvas>
    </Pressable>
  );
}
