import { useEffect, useState, useSyncExternalStore } from 'react';
import { Text, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withDelay, withTiming } from 'react-native-reanimated';
import { useSession } from '../../session/hooks';
import { hand, usePaper } from '../../theme';
import { Paper, useReducedMotion, useScreenParams, Wisp } from '../../ui';
import { VisitController } from './visitController';
import { visitNumber, visitNumberSize, visitSheetState } from './visitStreak';

function Butterfly({ still }: { still: boolean }) {
  const clock = useSharedValue(still ? 1 : 0);
  useEffect(() => {
    clock.value = still ? 1 : withDelay(350, withTiming(1, { duration: 2100, easing: Easing.linear }));
  }, [clock, still]);
  const style = useAnimatedStyle(() => {
    const u = clock.value,
      e = 0.5 - Math.cos(Math.PI * u) / 2,
      a = Math.sin(Math.PI * u),
      th = 2 * Math.PI * e;
    const x = 100 * (1 - e) + 58 * a * Math.sin(th);
    const y = 65 * (1 - e) - (66 * a * (1 - Math.cos(th))) / 1.4 - 24 * a;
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
      style={[{ width: 54, height: 46, position: 'absolute', right: 4, top: 46, zIndex: 2 }, style]}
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
  const n = streak?.current ?? 0;
  return (
    <>
      <Paper />
      <View style={{ paddingHorizontal: 16, paddingTop: 14, alignItems: 'center' }}>
        <View style={{ height: 292, width: '100%' }}>
          {['2deg', '-0.5deg'].map(rotation => (
            <View
              key={rotation}
              style={{
                position: 'absolute',
                top: 28,
                left: 18,
                width: 214,
                height: 246,
                borderRadius: 7,
                borderBottomRightRadius: 30,
                backgroundColor: p.glass,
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
            <Text style={{ fontSize: 18, color: p.link, fontWeight: '600', paddingTop: 14 }}>Visit streak</Text>
            {streak && (
              <>
                <Text
                  style={{
                    ...hand,
                    fontSize: visitNumberSize(n, 'page'),
                    color: p.ink,
                    flex: 1,
                    textAlignVertical: 'center',
                  }}
                  numberOfLines={1}
                  adjustsFontSizeToFit
                >
                  {visitNumber(n)}
                </Text>
                <Text style={{ ...hand, fontSize: 30, color: p.ink, marginBottom: 12 }}>
                  {n === 1 ? 'day' : 'days'}
                </Text>
                <Butterfly still={still} />
              </>
            )}
          </View>
          <View
            pointerEvents="none"
            style={{ position: 'absolute', right: -14, bottom: 0, transform: [{ scaleX: -1 }] }}
          >
            <Wisp
              width={158}
              clip={streak && (settled || still) ? 'daydream' : state.clip}
              onLoop={() => setSettled(true)}
              hide={['wingFar', 'bug', 'wingNear']}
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
        {streak && visits.best > n && (
          <Text style={{ fontSize: 16, fontWeight: '600', color: p.link, marginTop: 6 }}>
            Best: {visitNumber(visits.best)} {visits.best === 1 ? 'day' : 'days'}
          </Text>
        )}
      </View>
    </>
  );
}
