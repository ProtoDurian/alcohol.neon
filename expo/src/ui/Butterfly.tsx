import { useEffect, useMemo } from 'react';
import { Image, type ImageStyle, View } from 'react-native';
import Animated, {
  cancelAnimation,
  Easing,
  interpolate,
  type SharedValue,
  useAnimatedReaction,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { type branchLanding, landingAt, landingTime, touchdown } from './landing';
import { useInSight } from './motion';

const image = require('../../assets/visit_butterfly.webp');
const pi = Math.PI;
export type LandingPhase = 'flying' | 'touched' | 'landed';
/** The daily landing, drawn while it flies. Behind a sheet it flies on; under a full page it waits, and goes on from there. */
export function Landing({
  box,
  from,
  to,
  size,
  mirrored = false,
  onPhase,
}: ReturnType<typeof branchLanding> & { size: number; mirrored?: boolean; onPhase: (phase: LandingPhase) => void }) {
  const clock = useSharedValue(0),
    active = useInSight();
  useEffect(() => {
    if (!active) return;
    clock.value = withTiming(
      1,
      { duration: landingTime * (1 - clock.value), easing: Easing.linear },
      done => done && scheduleOnRN(onPhase, 'landed'),
    );
    return () => cancelAnimation(clock);
  }, [clock, active, onPhase]);
  useAnimatedReaction(
    () => clock.value >= touchdown,
    (now, before) => {
      if (now && before === false) scheduleOnRN(onPhase, 'touched');
    },
  );
  const height = (size * 31) / 36;
  const style = useAnimatedStyle(() => {
    const at = landingAt(clock.value, from, to, box);
    return {
      transform: [
        { translateX: at.x - size / 2 },
        // Flutter draws it 2 under its path until it rests.
        { translateY: at.y - height / 2 + 2 },
        { rotate: `${mirrored ? -at.tilt : at.tilt}rad` },
        { scaleX: (mirrored ? -1 : 1) * at.scale * at.flap },
        { scaleY: at.scale },
      ],
    };
  });
  return (
    <View
      pointerEvents="none"
      style={{ position: 'absolute', top: 0, left: 0 }}
      importantForAccessibility="no-hide-descendants"
    >
      <Animated.Image source={image} style={[{ width: size, height }, style]} />
    </View>
  );
}
/** The butterfly at rest by the count, a little high; hidden while it flies. */
export function LandingMark({
  size,
  mirrored,
  hidden,
  style,
}: {
  size: number;
  mirrored?: boolean;
  hidden: boolean;
  style?: ImageStyle;
}) {
  return (
    <Image
      source={image}
      accessible={false}
      style={[
        {
          width: size,
          height: (size * 31) / 36,
          opacity: hidden ? 0 : 1,
          transform: [{ translateY: -2 }, { scaleX: mirrored ? -1 : 1 }],
        },
        style,
      ]}
    />
  );
}

// The sheet follows the original 110-step Hermite path, with a turn
// where it passes under the progress card and eleven wing beats.
function flight(width: number, x: number, y: number) {
  const k = width / 376;
  const keys = [
    [0, 300 * k, 14],
    [0.1, 290 * k, -22],
    [0.27, 190 * k, -58],
    [0.43, 64 * k, -14],
    [0.55, 42 * k, 78],
    [0.66, Math.min(130 * k, x - 10), 132],
    [0.77, Math.min(x + 44, 322 * k), y - 92],
    [0.88, x + 12, y - 44],
    [1, x, y],
  ];
  function at(u: number, c: number) {
    let i = 0;
    while (i < keys.length - 2 && u > keys[i + 1][0]) i++;
    const a = keys[i],
      b = keys[i + 1],
      h = b[0] - a[0],
      t = (u - a[0]) / h;
    const m = (j: number) =>
      j === 0 || j === keys.length - 1 ? 0 : (keys[j + 1][c] - keys[j - 1][c]) / (keys[j + 1][0] - keys[j - 1][0]);
    return (
      (2 * t ** 3 - 3 * t * t + 1) * a[c] +
      (t ** 3 - 2 * t * t + t) * h * m(i) +
      (3 * t * t - 2 * t ** 3) * b[c] +
      (t ** 3 - t * t) * h * m(i + 1)
    );
  }
  let face = 1;
  return Array.from({ length: 111 }, (_, i) => {
    const u = i / 110,
      end = i === 110;
    const vx = (at(Math.min(1, u + 0.004), 1) - at(Math.max(0, u - 0.004), 1)) / 0.008;
    face += ((u > 0.93 || vx <= 120 ? 1 : -1) - face) * 0.22;
    const wave = 2 * pi * u * 11;
    const wing = 0.38 + 0.62 * (0.5 + 0.5 * Math.cos(wave));
    const size = end ? 1 : Math.min(1.35, 0.7 + 0.55 * Math.sin(pi * Math.min(1, u * 1.02)) + 0.3 * u);
    return {
      x: at(u, 1),
      y: at(u, 2) + 5 * Math.sin(wave) * Math.sin(pi * u),
      angle: 12 * Math.sin(u * 9) * (1 - u),
      sx: end ? 1 : size * (face < 0 ? -1 : 1) * Math.max(0.2, Math.abs(face)) * wing,
      sy: size,
    };
  });
}
export function dip(time: number, values: number[]) {
  'worklet';
  const t = Math.max(0, Math.min(1, (time - 2940) / 560));
  return interpolate(Easing.bezierFn(0, 0, 0.58, 1)(t), [0, 0.3, 0.65, 1], values);
}
export function SheetFlight({
  clock,
  width,
  x,
  y,
  offset,
  rest = 3700,
}: {
  clock: SharedValue<number>;
  width: number;
  x: number;
  y: number;
  offset: SharedValue<number>;
  rest?: number;
}) {
  const frames = useMemo(() => flight(width, x, y), [width, x, y]);
  const style = useAnimatedStyle(() => {
    const ms = clock.value;
    const q = Math.min(110, Math.max(0, ((ms - 300) / 2700) * 110));
    const i = Math.min(109, Math.floor(q)),
      a = frames[i],
      b = frames[i + 1],
      t = q - i;
    const flutter = ms - rest - 6000;
    const v = flutter < 0 ? 0 : Math.min(1, flutter / 1300);
    const s = Math.sin(2 * pi * v);
    return {
      transform: [
        { translateX: a.x + (b.x - a.x) * t + 9 * s },
        { translateY: a.y + (b.y - a.y) * t - offset.value - 20 * Math.sin(pi * v) },
        { rotate: `${a.angle + (b.angle - a.angle) * t + 8 * s}deg` },
        {
          scaleX: (a.sx + (b.sx - a.sx) * t) * (1 - 0.6 * Math.abs(Math.sin(5 * pi * v))),
        },
        { scaleY: a.sy + (b.sy - a.sy) * t },
      ],
    };
  });
  const squash = useAnimatedStyle(() => ({
    transform: [{ translateY: dip(clock.value, [0, 6, -3, 0]) }, { scaleX: dip(clock.value, [1, 0.6, 1, 1]) }],
  }));
  return (
    <Animated.View
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={[{ width: 38, height: 32.7, position: 'absolute', top: 0, left: 0 }, style]}
    >
      <Animated.Image source={image} style={[{ width: 38, height: 32.7, transformOrigin: '32% 80%' }, squash]} />
    </Animated.View>
  );
}
