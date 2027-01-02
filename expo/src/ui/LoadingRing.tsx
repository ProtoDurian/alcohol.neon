import { Canvas, Group, Path, Skia, vec } from '@shopify/react-native-skia';
import { useEffect, useMemo } from 'react';
import { View, type ViewStyle } from 'react-native';
import { Easing, useDerivedValue, useSharedValue, withRepeat, withTiming } from 'react-native-reanimated';
import { usePaper } from '../theme';
import { useMotionEnabled, useReducedMotion } from './motion';

const ease = Easing.bezierFn(0.4, 0, 0.2, 1);
const cycle = 1333 * 2222;

/** Flutter's Material ring. Each arc grows and shrinks as the whole ring turns. */
export function LoadingRing({
  size = 36,
  stroke = 4,
  color,
  track,
  style,
}: {
  size?: number;
  stroke?: number;
  color?: string;
  track?: string;
  style?: ViewStyle;
}) {
  const paper = usePaper();
  const moving = useMotionEnabled();
  const still = useReducedMotion();
  const time = useSharedValue(0);
  useEffect(() => {
    time.value = moving && !still ? withRepeat(withTiming(cycle, { duration: cycle, easing: Easing.linear }), -1) : 333;
  }, [moving, still, time]);
  const center = size / 2 + stroke;
  const circle = useMemo(() => {
    return Skia.PathBuilder.Make()
      .addCircle(center, center, size / 2)
      .detach();
  }, [center, size]);
  const turn = useDerivedValue(() => time.value / 1333);
  const start = useDerivedValue(() => 0.75 * ease(Math.max(0, (turn.value % 1) * 2 - 1)));
  const end = useDerivedValue(() => 0.75 * ease(Math.min(1, (turn.value % 1) * 2)));
  const rotation = useDerivedValue(() => [{ rotate: 2 * Math.PI * (time.value / 2222 + (turn.value % 1) / 4 - 0.25) }]);
  // The stroke straddles the edge of the box. Leave room for the square caps.
  return (
    <View accessibilityRole="progressbar" style={[{ alignItems: 'center' }, style]}>
      <View style={{ width: size, height: size }}>
        <Canvas style={{ position: 'absolute', left: -stroke, top: -stroke, width: center * 2, height: center * 2 }}>
          {track && <Path path={circle} style="stroke" strokeWidth={stroke} color={track} />}
          <Group origin={vec(center, center)} transform={rotation}>
            <Path
              path={circle}
              start={start}
              end={end}
              style="stroke"
              strokeWidth={stroke}
              strokeCap="square"
              color={color ?? paper.primary}
            />
          </Group>
        </Canvas>
      </View>
    </View>
  );
}
