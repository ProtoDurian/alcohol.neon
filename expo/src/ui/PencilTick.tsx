import { Canvas, Circle, Group, LinearGradient, Path, Shadow, vec } from '@shopify/react-native-skia';
import { useEffect } from 'react';
import { Pressable } from 'react-native-gesture-handler';
import { Easing, interpolate, useDerivedValue, useSharedValue, withTiming } from 'react-native-reanimated';
import { circles, wash } from '../pencilPaths';

const mark = 'M4 13.5 C6 14.7 7.5 16.5 8.6 18.8 C11 12.5 14.5 8 20.5 4.5';
type Props = { name: string; done: boolean; still: boolean; dark: boolean; onPress: () => void };
export function PencilTick({ name, done, still, dark, onPress }: Props) {
  const ink = useSharedValue(done ? 550 : 0);
  const press = useSharedValue(0);
  useEffect(() => {
    ink.value = done && !still ? withTiming(550, { duration: 550, easing: Easing.linear }) : done ? 550 : 0;
  }, [done, still, ink]);
  const tick = useDerivedValue(() => Easing.bezierFn(0.33, 1, 0.68, 1)(Math.min(1, ink.value / 300)));
  const fill = useDerivedValue(() => interpolate(ink.value, [120, 420], [0, 1], 'clamp'));
  const edge = useDerivedValue(() => interpolate(ink.value, [300, 550], [0, 1], 'clamp'));
  const grow = useDerivedValue(() => [{ scale: interpolate(ink.value, [120, 500], [0.3, 1], 'clamp') }]);
  const transform = useDerivedValue(() => [{ translateY: done ? 1 : press.value }, { scale: 1 - 0.03 * press.value }]);
  const line = dark ? '#85caff' : '#416078';
  const shape = circles[Array.from(name).reduce((sum, c) => sum + c.charCodeAt(0), 0) % 3];
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={done ? `Done. Undo ${name}` : `Check in ${name}`}
      onPress={onPress}
      onPressIn={() => {
        press.value = still ? 1 : withTiming(1, { duration: 80 });
      }}
      onPressOut={() => {
        press.value = still ? 0 : withTiming(0, { duration: 140 });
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
            <Shadow dx={0} dy={done ? 1 : 3} blur={done ? 1 : 3} color="#14304a47" />
          </Circle>
          <Group origin={vec(24, 24)} transform={grow} opacity={fill}>
            <Path path={wash} color={dark ? '#215078' : '#b3e3ff'} />
          </Group>
          <Path path={wash} style="stroke" strokeWidth={1.6} color={dark ? '#3b77a6' : '#8fcbec'} opacity={edge} />
          <Group color={line} style="stroke" strokeCap="round" strokeJoin="round">
            <Path path={shape[0]} strokeWidth={2.3} />
            <Path path={shape[1]} strokeWidth={1.1} opacity={0.55} />
            <Group transform={[{ translateX: 10.5 }, { translateY: 3.5 }, { scale: 1.375 }]}>
              <Path path={mark} strokeWidth={3.1} end={tick} />
            </Group>
          </Group>
        </Group>
      </Canvas>
    </Pressable>
  );
}
