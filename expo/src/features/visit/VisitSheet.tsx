import { useEffect, useState, useSyncExternalStore } from 'react';
import { Text, View } from 'react-native';
import Animated, {
  cancelAnimation,
  Easing,
  type SharedValue,
  useAnimatedReaction,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import { Grain, useReducedMotion, useScreenParams, Wisp } from '../../ui';
import { Hand, SheetSky, useSheetBottom, useSheetInk } from '../../ui/DaySheet';
import { useMotionEnabled } from '../../ui/motion';
import { type VisitController, visitsOf } from './visitController';
import { fit, flightStart, numberScale, page, room, stage } from './visitPage';
import { visitNumber, visitNumberSize, visitSheetState } from './visitStreak';

const hidden = ['wingFar', 'bug', 'wingNear'];
const leaf = { borderRadius: 7, borderBottomRightRadius: 30 };
const sheetOfPaper = { position: 'absolute', width: page.width, height: page.height, ...leaf } as const;
/** The flight waits, then flies. */
const wait = 350,
  fly = 2100;

function Butterfly({
  clock,
  from,
  long,
}: {
  clock: SharedValue<number>;
  from: { x: number; y: number };
  long: boolean;
}) {
  const { side, top } = room(long);
  const style = useAnimatedStyle(() => {
    const u = Math.min(1, Math.max(0, (clock.value - wait) / fly)),
      e = 0.5 - Math.cos(Math.PI * u) / 2,
      a = Math.sin(Math.PI * u),
      th = 2 * Math.PI * e;
    const scale = 0.7 + 0.3 * e + 0.25 * a;
    return {
      transform: [
        { translateX: from.x * (1 - e) + 58 * a * Math.sin(th) },
        { translateY: from.y * (1 - e) - (66 * a * (1 - Math.cos(th))) / 1.4 - 24 * a },
        { rotate: `${10 * Math.sin(th) * a}deg` },
        { scaleX: scale * (1 - 0.6 * Math.abs(Math.sin(Math.PI * 9 * u))) },
        { scaleY: scale },
      ],
    };
  });
  return (
    <Animated.Image
      source={require('../../../assets/visit_butterfly.webp')}
      style={[{ width: 54, height: (54 * 31) / 36, position: 'absolute', right: -side, top: -top }, style]}
    />
  );
}

/** The number with the butterfly on it, smaller where it would not fit. */
function Count({
  n,
  clock,
  width,
  onPlaced,
}: {
  n: number;
  clock: SharedValue<number>;
  /** The stage's width. */
  width: number;
  onPlaced: () => void;
}) {
  const [size, setSize] = useState<{ width: number; height: number }>();
  const long = n > 99;
  const { top } = room(long);
  const font = visitNumberSize(n, 'page');
  return (
    // Wider than its box, so the number shows its own width before it shrinks.
    <View
      style={{
        position: 'absolute',
        top: fit.top,
        left: -200,
        right: -200,
        height: fit.height,
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      <View
        style={{ paddingTop: top, opacity: size ? 1 : 0, transform: [{ scale: size ? numberScale(size, long) : 1 }] }}
      >
        <View
          onLayout={e => {
            setSize(e.nativeEvent.layout);
            onPlaced();
          }}
        >
          <Hand size={font} style={{ lineHeight: font * 0.86 }}>
            {visitNumber(n)}
          </Hand>
          {size && <Butterfly clock={clock} long={long} from={flightStart(width, size, long)} />}
        </View>
      </View>
    </View>
  );
}

export function VisitSheet() {
  const params = useScreenParams<{ visits?: VisitController }>();
  const session = useSession(),
    p = usePaper(),
    ink = useSheetInk(),
    still = useReducedMotion(),
    active = useMotionEnabled();
  const [controller] = useState(() => params.visits ?? visitsOf(session));
  const visits: VisitController = controller;
  useSyncExternalStore(visits.subscribe, visits.snapshot);
  useEffect(() => {
    void visits.refresh();
  }, [visits]);
  const streak = visits.loading ? null : visits.streak;
  const state = visitSheetState(streak, visits.best, !!visits.greeting?.offline);
  const [settled, setSettled] = useState(false);
  const { pad, below } = useSheetBottom(34);
  const [width, setWidth] = useState(0);
  const clock = useSharedValue(still ? wait + fly : 0);
  const [placed, setPlaced] = useState(false);
  const [landed, setLanded] = useState(false);
  const n = streak?.current ?? 0;
  useEffect(() => {
    const end = wait + fly;
    if (still) clock.value = end;
    if (still || !placed || !active) return;
    // Under something else the flight waits, and goes on from the same place.
    clock.value = withTiming(end, { duration: end - clock.value, easing: Easing.linear });
    return () => cancelAnimation(clock);
  }, [clock, placed, still, active]);
  // The news takes two frames to reach the sloth, so it leaves two frames before the landing.
  useAnimatedReaction(
    () => clock.value >= wait + fly - 33,
    (now, before) => {
      if (now && !before) scheduleOnRN(setLanded, true);
    },
  );

  return (
    <View>
      <SheetSky below={below} />
      <View style={{ paddingHorizontal: 16, paddingTop: 14, paddingBottom: pad }}>
        <View
          style={{
            width: 32,
            height: 4,
            borderRadius: 2,
            alignSelf: 'center',
            backgroundColor: ink.muted,
            opacity: 0.5,
          }}
        />
        <View style={{ height: stage.height }} onLayout={e => setWidth(e.nativeEvent.layout.width)}>
          {[
            { top: 26, transform: [{ rotate: '2deg' }] },
            { top: 29, transform: [{ rotate: '-0.5deg' }] },
          ].map(under => (
            <View
              key={under.top}
              style={[sheetOfPaper, { left: 18, backgroundColor: ink.under, boxShadow: ink.low }, under]}
            />
          ))}
          <View
            accessible
            accessibilityLabel={
              streak ? `Visit streak, ${visitNumber(n)} ${n === 1 ? 'day' : 'days'}` : 'Visit streak, loading'
            }
            style={[
              sheetOfPaper,
              {
                top: page.top,
                left: page.left,
                backgroundColor: p.glass,
                boxShadow: ink.lift,
                transform: [{ rotate: `${page.tilt}deg` }],
              },
            ]}
          >
            <Grain opacity={0.4} style={leaf} />
            <View
              style={{
                height: 50,
                alignItems: 'center',
                justifyContent: 'center',
                backgroundColor: p.accent,
                borderTopLeftRadius: 7,
                borderTopRightRadius: 7,
              }}
            >
              <Hand size={27} color={p.onAccent}>
                Visit streak
              </Hand>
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
                  backgroundColor: ink.edge,
                  boxShadow: '0px 1px 2px #00000059',
                }}
              />
            ))}
            <Hand size={36} style={{ position: 'absolute', top: fit.top + fit.height + 4, alignSelf: 'center' }}>
              {streak ? (n === 1 ? 'day' : 'days') : ''}
            </Hand>
            {streak && width > 0 && <Count n={n} clock={clock} width={width} onPlaced={() => setPlaced(true)} />}
          </View>
          <View
            pointerEvents="none"
            style={{ position: 'absolute', right: -stage.out, bottom: 0, transform: [{ scaleX: -1 }] }}
          >
            <Wisp
              width={stage.wisp}
              paused={placed && !landed && !still}
              clip={streak && (settled || still) ? 'daydream' : state.clip}
              onLoop={() => {
                if (state.clip === 'cheer' || state.clip === 'wave') setSettled(true);
              }}
              hide={hidden}
            />
          </View>
        </View>
        <Hand
          size={visitNumberSize(n + 1, 'line')}
          accessibilityLiveRegion="polite"
          adjustsFontSizeToFit
          style={{ textAlign: 'center' }}
        >
          {state.line}
        </Hand>
        <View style={{ minHeight: 22, marginTop: 6 }}>
          {streak && visits.best > n && (
            <Text style={{ fontSize: 16, lineHeight: 21.6, fontWeight: '600', textAlign: 'center', color: p.link }}>
              Best: {visitNumber(visits.best)} {visits.best === 1 ? 'day' : 'days'}
            </Text>
          )}
        </View>
      </View>
    </View>
  );
}
