import { Canvas, Fill, Group, RadialGradient, vec } from '@shopify/react-native-skia';
import { BlurView } from 'expo-blur';
import { useIsFocused } from 'expo-router';
import {
  type ComponentRef,
  createContext,
  memo,
  type RefObject,
  useContext,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
} from 'react';
import { Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Pressable as NativePressable } from 'react-native-gesture-handler';
import Animated, {
  cancelAnimation,
  Easing,
  type SharedValue,
  useAnimatedProps,
  useAnimatedStyle,
  useDerivedValue,
  useSharedValue,
  withRepeat,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Circle, Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { alpha, glassMotion, paperTints, usePaper } from '../theme';
import { MotionEnabled, useMotionEnabled, useReducedMotion } from './motion';
import { Paper } from './paper';
import type {
  AmbientBackdropProps,
  GlassProps,
  PaperCardProps,
  PaperTileProps,
  PressableProps,
  ProgressRingProps,
} from './types';

export function isCupertino() {
  return Platform.OS === 'ios';
}
const easing = Easing.bezier(...glassMotion.curve);
export const GlassTarget = createContext<RefObject<ComponentRef<typeof View> | null> | undefined>(undefined);
export const SetTabTarget = createContext<
  ((target: RefObject<ComponentRef<typeof View> | null> | undefined) => void) | null
>(null);

export function useTabTarget(ready = true) {
  const setTarget = useContext(SetTabTarget);
  const target = useRef<ComponentRef<typeof View>>(null);
  const focused = useIsFocused();
  useLayoutEffect(() => {
    if (!focused || !setTarget || !ready) return;
    setTarget(target);
    return () => setTarget(undefined);
  }, [focused, setTarget, ready]);
  return target;
}

function Glow({ at, size, color }: { at: [number, number]; size: [number, number]; color: string }) {
  const { width, height } = useWindowDimensions();
  const [w, h] = size;
  return (
    <Group
      transform={[
        { translateX: (width * (1 + at[0])) / 2 },
        { translateY: (height * (1 + at[1])) / 2 },
        { scaleX: w / h },
      ]}
    >
      <Fill>
        <RadialGradient c={vec(0, 0)} r={h / 2} colors={[color, alpha(color, 0)]} />
      </Fill>
    </Group>
  );
}

function DriftingGlow({
  phase,
  index,
  x,
  y,
  radius,
  color,
}: {
  phase: SharedValue<number>;
  index: number;
  x: number;
  y: number;
  radius: number;
  color: string;
}) {
  const { width, height } = useWindowDimensions();
  const style = useAnimatedStyle(() => {
    const k = phase.value + 1.7 * index;
    return {
      transform: [
        { translateX: 0.08 * width * Math.sin(k) },
        { translateY: 0.06 * height * Math.cos(0.8 * k) },
        { scale: 1 + 0.08 * Math.sin(1.3 * k) },
      ],
    };
  });
  const diameter = radius * 2;
  return (
    <Animated.View style={[{ position: 'absolute', left: x * width - radius, top: y * height - radius }, style]}>
      <Canvas style={{ width: diameter, height: diameter }} renderToHardwareTextureAndroid shouldRasterizeIOS>
        <Fill>
          <RadialGradient c={vec(radius, radius)} r={radius} colors={[color, alpha(color, 0)]} />
        </Fill>
      </Canvas>
    </Animated.View>
  );
}

const Sky = memo(function Sky({ accent, glows = [] }: Omit<AmbientBackdropProps, 'children'>) {
  const active = useContext(MotionEnabled);
  const p = usePaper();
  const still = useReducedMotion();
  const clock = useSharedValue(0);
  const start = useSharedValue(0);
  useEffect(() => {
    if (still || !active) return;
    start.value = (start.value + clock.value) % 1;
    clock.value = 0;
    clock.value = withRepeat(withTiming(1, { duration: 40000, easing: Easing.linear }), -1);
    return () => cancelAnimation(clock);
  }, [clock, start, still, active]);
  const phase = useDerivedValue(() => (Math.floor(((start.value + clock.value) % 1) * 600) * Math.PI) / 300);
  const color = accent ?? p.accent;
  return (
    <View
      pointerEvents="none"
      style={[StyleSheet.absoluteFill, { backgroundColor: p.dark ? '#0a0a0a' : '#f2f2f7', overflow: 'hidden' }]}
    >
      {glows.length > 0 && (
        <Canvas style={StyleSheet.absoluteFill} renderToHardwareTextureAndroid shouldRasterizeIOS>
          {glows.map(g => (
            <Glow key={g.at.join(',')} {...g} />
          ))}
        </Canvas>
      )}
      <DriftingGlow phase={phase} index={0} x={0.15} y={0.13} radius={330} color={alpha(color, p.dark ? 0.16 : 0.12)} />
      <DriftingGlow phase={phase} index={1} x={0.95} y={0.53} radius={300} color={alpha(color, p.dark ? 0.09 : 0.06)} />
      <DriftingGlow phase={phase} index={2} x={0.3} y={1} radius={300} color="#7c3aed0d" />
    </View>
  );
});

export function AmbientBackdrop({ children, accent, glows }: AmbientBackdropProps) {
  const active = useMotionEnabled();
  return (
    <MotionEnabled.Provider value={active}>
      <View style={{ flex: 1 }}>
        {accent ? <Sky accent={accent} glows={glows} /> : <Paper />}
        {children}
      </View>
    </MotionEnabled.Provider>
  );
}
export function Glass({ children, radius = 22, padding = 0, blur, strong, soft, style }: GlassProps) {
  const p = usePaper();
  const target = useContext(GlassTarget);
  return (
    <View
      style={[
        { borderRadius: radius },
        soft && { boxShadow: `0px 10px 24px -10px ${p.dark ? '#00000080' : '#0000001a'}` },
        style,
      ]}
    >
      <View
        style={{
          borderRadius: radius,
          overflow: 'hidden',
          borderColor: p.edge,
          borderWidth: 0.5,
          backgroundColor: strong ? p.strongFill : p.fill,
          padding,
        }}
      >
        {blur && (
          <BlurView
            blurTarget={target}
            blurMethod={target ? 'dimezisBlurViewSdk31Plus' : 'none'}
            tint={p.dark ? 'dark' : 'light'}
            intensity={96}
            style={StyleSheet.absoluteFill}
          />
        )}
        {soft && (
          <Svg style={StyleSheet.absoluteFill} width="100%" height="100%">
            <Defs>
              <LinearGradient id="sheen" x1="0" x2="0" y1="0" y2="1">
                <Stop offset="0" stopColor="white" stopOpacity={p.dark ? 0.09 : 0.55} />
                <Stop offset=".06" stopColor="white" stopOpacity={0} />
              </LinearGradient>
            </Defs>
            <Rect width="100%" height="100%" fill="url(#sheen)" />
          </Svg>
        )}
        {children}
      </View>
    </View>
  );
}

export function PaperCard({ children, color, radius = 22, padding = 0, gradient, style }: PaperCardProps) {
  const p = usePaper();
  return (
    <View
      style={[
        {
          padding,
          borderRadius: radius,
          backgroundColor: color ?? p.fill,
          borderTopColor: p.rim,
          borderTopWidth: 1,
          boxShadow: p.dark
            ? '0px 1px 3px #00000044, 0px 6px 16px -8px #00000099'
            : '0px 1px 3px #14304a14, 0px 6px 16px -8px #14304a40',
        },
        style,
      ]}
    >
      {gradient && (
        <Svg style={StyleSheet.absoluteFill} width="100%" height="100%">
          <Defs>
            <LinearGradient id="tint" x1="0" x2="1" y1="0" y2="1">
              {gradient.map((c, i) => (
                <Stop key={c} offset={i / Math.max(1, gradient.length - 1)} stopColor={c} />
              ))}
            </LinearGradient>
          </Defs>
          <Rect width="100%" height="100%" rx={radius} fill="url(#tint)" />
        </Svg>
      )}
      {children}
    </View>
  );
}

export function PaperTile({ icon, tint, color }: PaperTileProps) {
  const p = usePaper();
  return (
    <View
      style={{
        backgroundColor: tint ? paperTints[tint][p.dark ? 2 : 0] : color,
        width: tint ? 32 : 72,
        height: tint ? 32 : 72,
        borderRadius: tint ? 10 : 36,
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      {icon}
    </View>
  );
}

const AnimatedCircle = Animated.createAnimatedComponent(Circle);
export function ProgressRing({ value, size = 40, stroke = 4, track, children, child }: ProgressRingProps) {
  const p = usePaper();
  const still = useReducedMotion();
  const radius = (size - stroke) / 2;
  const circumference = 2 * Math.PI * radius;
  const clamped = Math.min(1, Math.max(0, value));
  const progress = useSharedValue(clamped);
  useEffect(() => {
    progress.value = withTiming(clamped, { duration: still ? 0 : glassMotion.slow, easing });
  }, [clamped, progress, still]);
  const props = useAnimatedProps(() => ({ strokeDashoffset: circumference * (1 - progress.value) }));
  return (
    <View style={{ width: size, height: size, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={size} height={size} style={StyleSheet.absoluteFill}>
        <Circle cx={size / 2} cy={size / 2} r={radius} fill="none" stroke={track ?? p.track} strokeWidth={stroke} />
        <AnimatedCircle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          stroke={p.accent}
          strokeWidth={stroke}
          strokeLinecap="round"
          strokeDasharray={circumference}
          rotation={-90}
          originX={size / 2}
          originY={size / 2}
          animatedProps={props}
        />
      </Svg>
      {child ?? children}
    </View>
  );
}
export function usePressScale(scale: number, rotate = '0deg') {
  const [down, setDown] = useState(false);
  const still = useReducedMotion();
  const factor = useSharedValue(1);
  useEffect(() => {
    factor.value = withTiming(down ? scale : 1, { duration: still ? 0 : glassMotion.fast, easing });
  }, [factor, down, scale, still]);
  const motion = useAnimatedStyle(() => ({ transform: [{ rotate }, { scale: factor.value }] }));
  return { motion, onPressIn: () => setDown(true), onPressOut: () => setDown(false) };
}
export function Pressable({ children, onTap, scale = 0.97, label, onLongPress, style }: PressableProps) {
  const { motion, ...handlers } = usePressScale(scale);
  return (
    <NativePressable
      accessibilityRole="button"
      accessibilityLabel={label}
      disabled={!onTap && !onLongPress}
      onPress={onTap}
      onLongPress={onLongPress}
      {...handlers}
      style={style}
    >
      <Animated.View style={motion}>{children}</Animated.View>
    </NativePressable>
  );
}
