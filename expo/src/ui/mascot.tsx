import { useContext, useEffect, useState } from 'react';
import { Image, useWindowDimensions, View } from 'react-native';
import Animated, {
  Easing,
  ReduceMotion,
  useAnimatedStyle,
  useSharedValue,
  withRepeat,
  withTiming,
} from 'react-native-reanimated';
import { usePaper } from '../theme';
import { MotionEnabled, useReducedMotion } from './motion';
import { AmbientBackdrop } from './surfaces';
import type {
  AppLoaderProps,
  BrandMarkProps,
  GlassLoadingScreenProps,
  WispBranchProps,
  WispClip,
  WispProps,
} from './types';
import { Branch, Puppet } from './Wisp';

const clips = {
  daydream: { pose: 'sitting', clip: 'dream' },
  butterflyFlight: { pose: 'sitting', clip: 'flight' },
  wave: { pose: 'sitting', clip: 'wave' },
  sway: { pose: 'sitting', clip: 'sway' },
  cheer: { pose: 'sitting', clip: 'cheer' },
  sleepy: { pose: 'sitting', clip: 'sleepy' },
  crawl: { pose: 'crawling', clip: 'crawl' },
  lookAround: { pose: 'crawling', clip: 'rest' },
  crawlNap: { pose: 'crawling', clip: 'nap' },
  climb: { pose: 'hanging', clip: 'climb' },
  swing: { pose: 'hanging', clip: 'swing' },
  hangNap: { pose: 'hanging', clip: 'nap' },
} as const satisfies Record<WispClip, Pick<import('react').ComponentProps<typeof Puppet>, 'clip' | 'pose'>>;
export function Wisp({ clip, width, still, paused, semanticLabel, onLoop, hide }: WispProps) {
  const reduce = useReducedMotion();
  const [available, setAvailable] = useState(0);
  return (
    <View onLayout={e => setAvailable(e.nativeEvent.layout.width)} style={{ width: width ?? '100%' }}>
      {(width || available) > 0 && (
        <Puppet
          {...clips[clip]}
          width={width ?? available}
          still={reduce || !!still}
          paused={paused}
          semanticLabel={semanticLabel}
          decorative={!semanticLabel}
          onLoop={onLoop}
          hide={hide}
        />
      )}
    </View>
  );
}
export function WispBranch({ wispLeft, wispWidth }: WispBranchProps) {
  const { width } = useWindowDimensions();
  return <Branch width={width} stageWidth={wispWidth} left={wispLeft} />;
}
export function BrandMark({ wisp = 200, wordmark = 54 }: BrandMarkProps) {
  const p = usePaper();
  return (
    <View
      accessible
      accessibilityRole="image"
      accessibilityLabel="LazyTax"
      style={{ alignItems: 'center', gap: wordmark * 0.19 }}
    >
      <Image
        resizeMode="contain"
        source={require('../../assets/wisp0.webp')}
        style={{ height: wisp, width: wisp * (522 / 570) }}
      />
      <Image
        resizeMode="contain"
        source={p.dark ? require('../../assets/gaegu1.png') : require('../../assets/gaegu0.png')}
        style={{ height: wordmark, width: wordmark * (677 / 177) }}
      />
    </View>
  );
}
export function AppLoader({ size = 140 }: AppLoaderProps) {
  const active = useContext(MotionEnabled);
  const still = useReducedMotion();
  const [show, setShow] = useState(false);
  const opacity = useSharedValue(0);
  const fade = useAnimatedStyle(() => ({ opacity: opacity.value }));
  const clock = useSharedValue(0);
  useEffect(() => {
    const timer = setTimeout(() => setShow(true), 300);
    return () => clearTimeout(timer);
  }, []);
  useEffect(() => {
    if (show)
      opacity.value = withTiming(1, {
        duration: 200,
        easing: Easing.bezier(0, 0, 0.58, 1),
        reduceMotion: ReduceMotion.Never,
      });
  }, [show, opacity]);
  useEffect(() => {
    clock.value =
      active && show && !still ? withRepeat(withTiming(1, { duration: 3200, easing: Easing.linear }), -1) : 0;
  }, [show, clock, still, active]);
  const body = useAnimatedStyle(() => {
    const lean = Math.sin(Math.PI * Math.min(1, clock.value / 0.8)) ** 2;
    return { transform: [{ rotate: `${1.2 * lean}deg` }, { scaleY: 1 + 0.018 * lean }] };
  });
  const fly = useAnimatedStyle(() => {
    const t = clock.value;
    const u = Math.min(1, t / 0.8);
    const angle = 2 * Math.PI * (1 - (1 - u) ** 1.5);
    const x = 10 * Math.sin(angle) + 4 * Math.sin(2 * angle);
    const y = -13 * (1 - Math.cos(angle));
    return {
      transform: [
        { translateX: x },
        { translateY: y },
        { rotate: `${-14 * Math.sin(angle)}deg` },
        { scale: 1 + 0.125 * (1 - Math.cos(angle)) },
      ],
    };
  });
  const wings = useAnimatedStyle(() => {
    const t = clock.value;
    const flap =
      t < 0.8
        ? 1 - 0.5 * Math.sin((11 * Math.PI * t) / 0.8) ** 2
        : 1 - 0.3 * Math.sin((Math.PI * (t - 0.8)) / 0.2) ** 2;
    return { transform: [{ rotate: '33deg' }, { scaleY: flap }, { rotate: '-33deg' }] };
  });
  return (
    <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
      {show && (
        <Animated.View
          accessible
          accessibilityRole="image"
          accessibilityLabel="Loading"
          style={[{ width: 140, height: 140, transform: [{ scale: size / 140 }] }, fade]}
        >
          <Animated.Image
            source={require('../../assets/wisp_loader_body.webp')}
            style={[
              { position: 'absolute', left: 6, top: 10, width: 113.4, height: 128, transformOrigin: 'center bottom' },
              body,
            ]}
          />
          <Animated.View style={[{ position: 'absolute', left: 104.1, top: 28.4, width: 19.1, height: 17.5 }, fly]}>
            <Animated.Image
              source={require('../../assets/wisp_loader_butterfly.webp')}
              style={[{ width: '100%', height: '100%', transformOrigin: '21% 80%' }, wings]}
            />
          </Animated.View>
        </Animated.View>
      )}
    </View>
  );
}
export function GlassLoadingScreen({ launch }: GlassLoadingScreenProps) {
  return (
    <AmbientBackdrop>
      <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
        {launch ? <BrandMark /> : <AppLoader />}
      </View>
    </AmbientBackdrop>
  );
}
