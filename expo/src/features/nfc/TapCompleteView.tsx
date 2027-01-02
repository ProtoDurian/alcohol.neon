import { useCallback, useEffect, useState } from 'react';
import { View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withRepeat, withTiming } from 'react-native-reanimated';
import Svg, { Circle } from 'react-native-svg';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import {
  ErrorPage,
  GlassButton,
  GlassMessage,
  GlassPage,
  useNavigation,
  useReducedMotion,
  useScreenParams,
} from '../../ui';
import { useMotionEnabled } from '../../ui/motion';
import { completeTag } from './tapComplete';

function CheckingRing() {
  const p = usePaper();
  const moving = useMotionEnabled();
  const still = useReducedMotion();
  const turn = useSharedValue(0);
  useEffect(() => {
    turn.value = moving && !still ? withRepeat(withTiming(360, { duration: 1000, easing: Easing.linear }), -1) : 0;
  }, [moving, still, turn]);
  const spin = useAnimatedStyle(() => ({ transform: [{ rotate: `${turn.value}deg` }] }));
  return (
    <Animated.View accessibilityRole="progressbar" style={spin}>
      <Svg width={30} height={30}>
        <Circle cx={15} cy={15} r={13.5} fill="none" stroke={p.accent} strokeWidth={3} strokeDasharray={[60, 25]} />
      </Svg>
    </Animated.View>
  );
}

export default function TapCompleteView() {
  const session = useSession();
  const nav = useNavigation();
  const { tagId } = useScreenParams<{ tagId: string }>();
  const [result, setResult] = useState<Awaited<ReturnType<typeof completeTag>>>();
  const run = useCallback(async () => {
    setResult(undefined);
    setResult(await completeTag(session, tagId));
  }, [session, tagId]);
  useEffect(() => {
    void run();
  }, [run]);
  return (
    <GlassPage title="NFC tag">
      <View style={{ height: 16 }} />
      {result && 'problem' in result ? (
        <ErrorPage
          problem={result.problem}
          screen="tap_complete"
          doing={result.name ? `tick ${result.name}` : 'check the tag'}
          thing="tag"
          onRetry={run}
        />
      ) : (
        <GlassMessage
          title={result?.title ?? 'Checking your tag…'}
          body={result?.body}
          visual={!result ? <CheckingRing /> : undefined}
          actions={result ? <GlassButton label="Back to dashboard" onPressed={() => nav.pop()} /> : undefined}
        />
      )}
    </GlassPage>
  );
}
