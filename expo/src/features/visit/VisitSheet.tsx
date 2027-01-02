import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Image, ScrollView, Text, View } from 'react-native';
import Animated, {
  cancelAnimation,
  Easing,
  type SharedValue,
  useAnimatedStyle,
  useSharedValue,
  withDelay,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';
import { useSession } from '../../session/hooks';
import { hand, usePaper } from '../../theme';
import { Paper, useReducedMotion, useScreenParams, Wisp } from '../../ui';
import { VisitController } from './visitController';
import { visitNumber, visitNumberSize, visitSheetState } from './visitStreak';

const hidden = ['wingFar', 'bug', 'wingNear'];
const wispWidth = 196;

function Butterfly({
  clock,
  still,
  long,
  from,
}: {
  clock: SharedValue<number>;
  still: boolean;
  long: boolean;
  from?: { x: number; y: number };
}) {
  const style = useAnimatedStyle(() => {
    const u = still ? 1 : clock.value,
      e = 0.5 - Math.cos(Math.PI * u) / 2,
      a = Math.sin(Math.PI * u),
      th = 2 * Math.PI * e;
    const x = (from?.x ?? 0) * (1 - e) + 58 * a * Math.sin(th);
    const y = (from?.y ?? 0) * (1 - e) - (66 * a * (1 - Math.cos(th))) / 1.4 - 24 * a;
    const scale = 0.7 + 0.3 * e + 0.25 * a;
    return {
      transform: [
        { translateX: x },
        { translateY: y },
        { rotate: `${10 * Math.sin(th) * a}deg` },
        { scaleX: scale * (1 - 0.6 * Math.abs(Math.sin(Math.PI * 9 * u))) },
        { scaleY: scale },
      ],
    };
  });
  return (
    <Animated.Image
      source={require('../../../assets/visit_butterfly.webp')}
      style={[
        {
          width: 54,
          height: (54 * 31) / 36,
          position: 'absolute',
          right: long ? -24 : -38,
          top: long ? -36 : -12,
          opacity: still || from ? 1 : 0,
        },
        style,
      ]}
    />
  );
}
export function VisitSheet() {
  const params = useScreenParams<{ visits?: VisitController }>();
  const session = useSession(),
    p = usePaper(),
    still = useReducedMotion();
  const [controller] = useState(() => params.visits ?? new VisitController(session));
  const visits: VisitController = controller;
  useSyncExternalStore(visits.subscribe, visits.snapshot);
  useEffect(() => {
    void visits.refresh();
  }, [visits]);
  const streak = visits.loading ? null : visits.streak;
  const state = visitSheetState(streak, visits.best, !!visits.greeting?.offline);
  const [settled, setSettled] = useState(false);
  const bottom = useSafeAreaInsets().bottom;
  const stage = useRef<import('react').ComponentRef<typeof View>>(null);
  const bug = useRef<import('react').ComponentRef<typeof View>>(null);
  const [from, setFrom] = useState<{ x: number; y: number }>();
  const clock = useSharedValue(still ? 1 : 0);
  const [flying, setFlying] = useState(false);
  const n = streak?.current ?? 0;
  const long = n > 99;
  const size = visitNumberSize(n, 'page');
  const days = n === 1 ? 'day' : 'days';
  useEffect(() => {
    if (still) {
      clock.value = 1;
      setFlying(false);
      return;
    }
    if (!from) return;
    setFlying(true);
    clock.value = withDelay(
      350,
      withTiming(1, { duration: 2100, easing: Easing.linear }, finished => {
        if (finished) scheduleOnRN(setFlying, false);
      }),
    );
    return () => cancelAnimation(clock);
  }, [clock, from, still]);

  function measure() {
    if (still || from) return;
    stage.current?.measureInWindow((x, y, width, height) => {
      bug.current?.measureInWindow((bx, by, bw, bh) => {
        if (!width || !bw) return;
        const dx = x + width + 14 - (wispWidth * 551) / 720 - bx - bw / 2;
        const dy = y + height - wispWidth * (1 - 290 / 720) - by - bh / 2;
        // The number sits inside the page tilted by -3 degrees.
        const angle = (3 * Math.PI) / 180;
        setFrom(
          value =>
            value ?? {
              x: dx * Math.cos(angle) - dy * Math.sin(angle),
              y: dx * Math.sin(angle) + dy * Math.cos(angle),
            },
        );
      });
    });
  }
  return (
    <>
      <Paper />
      <ScrollView
        style={{ flexGrow: 0 }}
        contentContainerStyle={{
          paddingHorizontal: 16,
          paddingTop: 14,
          paddingBottom: Math.max(34, bottom + 8),
          alignItems: 'center',
        }}
      >
        <View style={{ width: 32, height: 4, borderRadius: 2, backgroundColor: p.muted, opacity: 0.5 }} />
        <View ref={stage} collapsable={false} style={{ height: 292, width: '100%' }}>
          {['2deg', '-0.5deg'].map((rotation, index) => (
            <View
              key={rotation}
              style={{
                position: 'absolute',
                top: index ? 29 : 26,
                left: 18,
                width: 214,
                height: 246,
                borderRadius: 7,
                borderBottomRightRadius: 30,
                backgroundColor: p.dark ? '#454558' : '#f1e6d0',
                elevation: 2,
                transform: [{ rotate: rotation }],
              }}
            />
          ))}
          <View
            style={{
              position: 'absolute',
              top: 22,
              left: 14,
              width: 214,
              height: 246,
              alignItems: 'center',
              borderRadius: 7,
              borderBottomRightRadius: 30,
              backgroundColor: p.glass,
              elevation: 4,
              transform: [{ rotate: '-3deg' }],
            }}
          >
            <Image
              source={require('../../../assets/grain.png')}
              resizeMode="repeat"
              style={{
                position: 'absolute',
                width: '100%',
                height: '100%',
                opacity: 0.4,
                borderRadius: 7,
                borderBottomRightRadius: 30,
              }}
            />
            <View
              style={{
                height: 50,
                width: '100%',
                alignItems: 'center',
                justifyContent: 'center',
                backgroundColor: p.accent,
                borderTopLeftRadius: 7,
                borderTopRightRadius: 7,
              }}
            >
              <Text style={{ ...hand, fontSize: 27, color: p.onAccent }}>Visit streak</Text>
            </View>
            {(['left', 'right'] as const).map(side => (
              <View
                key={side}
                style={{
                  position: 'absolute',
                  [side]: 46,
                  top: -9,
                  width: 8,
                  height: 22,
                  borderRadius: 4,
                  backgroundColor: p.dark ? '#20202e' : '#dccfb6',
                  elevation: 2,
                }}
              />
            ))}
            <View
              style={{
                height: 129,
                width: 182,
                marginTop: 22,
                paddingHorizontal: long ? 24 : 38,
                paddingTop: long ? 36 : 12,
                justifyContent: 'center',
                alignItems: 'center',
              }}
            >
              {streak && (
                <View>
                  <Text
                    style={{ ...hand, fontSize: size, lineHeight: size * 0.86, color: p.ink }}
                    numberOfLines={1}
                    adjustsFontSizeToFit
                  >
                    {visitNumber(n)}
                  </Text>
                  <View
                    ref={bug}
                    collapsable={false}
                    onLayout={measure}
                    style={{
                      position: 'absolute',
                      width: 54,
                      height: (54 * 31) / 36,
                      right: long ? -24 : -38,
                      top: long ? -36 : -12,
                    }}
                  />
                  <Butterfly clock={clock} still={still} long={long} from={from} />
                </View>
              )}
            </View>
            <Text style={{ ...hand, fontSize: 36, color: p.ink, marginTop: 4 }}>{streak ? days : ''}</Text>
          </View>
          <View
            pointerEvents="none"
            style={{ position: 'absolute', right: -14, bottom: 0, transform: [{ scaleX: -1 }] }}
          >
            <Wisp
              width={wispWidth}
              paused={flying}
              clip={streak && (settled || still) ? 'daydream' : state.clip}
              onLoop={() => {
                if (state.clip === 'cheer' || state.clip === 'wave') setSettled(true);
              }}
              hide={hidden}
            />
          </View>
        </View>
        <Text
          accessibilityLiveRegion="polite"
          numberOfLines={1}
          adjustsFontSizeToFit
          style={{ ...hand, color: p.ink, fontSize: visitNumberSize(n + 1, 'line') }}
        >
          {state.line}
        </Text>
        <View style={{ minHeight: 22, marginTop: 6 }}>
          {streak && visits.best > n && (
            <Text style={{ fontSize: 16, fontWeight: '600', color: p.link }}>
              Best: {visitNumber(visits.best)} {visits.best === 1 ? 'day' : 'days'}
            </Text>
          )}
        </View>
      </ScrollView>
    </>
  );
}
