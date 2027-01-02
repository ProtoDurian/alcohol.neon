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

const pieces = Array.from({ length: 28 }, (_, i) => i);
function Piece({ index, progress }: { index: number; progress: SharedValue<number> }) {
  const angle = -Math.PI / 2 + Math.sin(index * 23) * 1.2;
  const speed = 150 + ((index * 37) % 170);
  const style = useAnimatedStyle(() => {
    const t = progress.value,
      rise = (1 - (1 - t) ** 3) * speed;
    return {
      opacity: Math.min(1, (1 - t) / 0.3),
      transform: [
        { translateX: Math.cos(angle) * rise },
        { translateY: Math.sin(angle) * rise + 150 * t * t },
        { rotate: `${t * (4 + (index % 5))}rad` },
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
    <View pointerEvents="none" style={{ position: 'absolute', right: 75, top: 147 }}>
      {pieces.map(id => (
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
    const timers = wingBeats.map(ms => setTimeout(() => impactAsync(ImpactFeedbackStyle.Light), ms));
    return () => {
      for (const t of timers) clearTimeout(t);
    };
  }, [clock]);
  const style = useAnimatedStyle(() => {
    const index = Math.min(130, Math.floor(clock.value / 10));
    const f = frames[index];
    return {
      transform: [
        { translateX: f.x - 215 },
        { translateY: f.y - 173 },
        { rotate: `${f.turn}deg` },
        { scaleX: (f.width / 430) * f.flap },
        { scaleY: f.width / 430 },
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
        resizeMode="contain"
        style={[{ position: 'absolute', width: 430, height: 346 }, side]}
      />
      <Animated.Image
        source={require('../../../assets/butterfly_open.webp')}
        resizeMode="contain"
        style={[{ position: 'absolute', width: 430, height: 346 }, open]}
      />
    </Animated.View>
  );
}
