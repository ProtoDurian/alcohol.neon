import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { useEffect, useMemo } from 'react';
import { useWindowDimensions, View } from 'react-native';
import Animated, {
  Easing,
  type SharedValue,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { habitPalette } from '../../theme';
import { flightAt, wingBeats } from '../visit/flight';

const pieces = Array.from({ length: 28 }, (_, i) => {
  // A stable throw for each piece across renders and frames.
  const sample = (seed: number) => {
    const value = Math.sin(seed) * 10000;
    return value - Math.floor(value);
  };
  return {
    id: i,
    angle: -Math.PI / 2 + (sample(3 * i + 1) - 0.5) * 2.4,
    speed: 150 + sample(3 * i + 2) * 170,
    spin: sample(3 * i + 3) * Math.PI,
  };
});
function Piece({ index, progress }: { index: number; progress: SharedValue<number> }) {
  const { angle, speed, spin } = pieces[index];
  const style = useAnimatedStyle(() => {
    const t = progress.value,
      rise = Easing.bezierFn(0, 0, 0.58, 1)(t) * speed;
    return {
      opacity: Math.min(1, (1 - t) / 0.3),
      transform: [
        { translateX: Math.cos(angle) * rise },
        { translateY: Math.sin(angle) * rise + 150 * t * t },
        { rotate: `${spin + t * (4 + (index % 5))}rad` },
      ],
    };
  });
  return (
    <Animated.View
      style={[
        {
          position: 'absolute',
          left: -4,
          top: -2.25,
          width: 8,
          height: 4.5,
          borderRadius: 1.5,
          backgroundColor: habitPalette[index % habitPalette.length],
        },
        style,
      ]}
    />
  );
}
export function Confetti() {
  const clock = useSharedValue(0);
  useEffect(() => {
    clock.value = withTiming(1, { duration: 1400, easing: Easing.linear });
  }, [clock]);
  return (
    <View pointerEvents="none" style={{ position: 'absolute', right: 75, top: 147, width: 0, height: 0 }}>
      {pieces.map(({ id }) => (
        <Piece key={id} index={id} progress={clock} />
      ))}
    </View>
  );
}
export function Flight({ x, y }: { x: number; y: number }) {
  const { width } = useWindowDimensions(),
    clock = useSharedValue(0);
  const frames = useMemo(() => Array.from({ length: 131 }, (_, i) => flightAt(i * 10, { x, y }, width)), [width, x, y]);
  useEffect(() => {
    clock.value = withTiming(1300, { duration: 1300, easing: Easing.linear });
    void impactAsync(ImpactFeedbackStyle.Medium);
    const timers = wingBeats
      .filter(ms => flightAt(ms, { x, y }, width).y > 0)
      .map(ms => setTimeout(() => impactAsync(ImpactFeedbackStyle.Light), ms));
    return () => {
      for (const t of timers) clearTimeout(t);
    };
  }, [clock, x, y, width]);
  const style = useAnimatedStyle(() => {
    const frame = clock.value / 10;
    const index = Math.min(129, Math.floor(frame));
    const a = frames[index];
    const b = frames[index + 1];
    const t = frame - index;
    const scale = (a.width + (b.width - a.width) * t) / 430;
    return {
      transform: [
        { translateX: a.x + (b.x - a.x) * t - 215 },
        { translateY: a.y + (b.y - a.y) * t - 173 },
        { rotate: `${a.turn + (b.turn - a.turn) * t}deg` },
        { scaleX: scale * (a.flap + (b.flap - a.flap) * t) },
        { scaleY: scale },
      ],
    };
  });
  const side = useAnimatedStyle(() => ({ opacity: clock.value < 160 ? 1 : 0 }));
  const open = useAnimatedStyle(() => ({ opacity: clock.value >= 160 ? 1 : 0 }));
  return (
    <Animated.View
      pointerEvents="none"
      style={[{ position: 'absolute', width: 430, height: 346, left: 0, top: 0, zIndex: 12 }, style]}
    >
      <Animated.Image
        source={require('../../../assets/visit_butterfly.webp')}
        resizeMode="stretch"
        style={[{ position: 'absolute', width: 430, height: (430 * 105) / 122, top: 173 - (215 * 105) / 122 }, side]}
      />
      <Animated.Image
        source={require('../../../assets/butterfly_open.webp')}
        resizeMode="stretch"
        style={[{ position: 'absolute', width: 430, height: (430 * 514) / 640, top: 173 - (215 * 514) / 640 }, open]}
      />
    </Animated.View>
  );
}
