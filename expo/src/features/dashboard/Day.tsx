import { useEffect, useState, useSyncExternalStore } from 'react';
import { ScrollView, Text, useWindowDimensions, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { useFeatures } from '../../session/hooks';
import { hand, usePaper } from '../../theme';
import {
  GlassTextButton,
  Paper,
  PaperButton,
  PaperCard,
  ProgressRing,
  SheetFlight,
  useNavigation,
  useReducedMotion,
  useScreenParams,
  Wisp,
} from '../../ui';
import {
  type CircleMember,
  circleFriendLabel,
  circleOrder,
  myMember,
  ringValue,
  weekLine,
  weekTitle,
} from './circleWeek';
import type { DashboardController } from './dashboardController';
import type { Summary } from './summary';

function Friend({ f }: { f: CircleMember }) {
  const p = usePaper();
  return (
    <View
      accessible
      accessibilityLabel={circleFriendLabel(f)}
      style={{ flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 8 }}
    >
      <ProgressRing value={ringValue(f.percent)} size={40} stroke={3}>
        <Text style={{ color: p.ink, fontSize: 18 }}>{f.name[0]}</Text>
      </ProgressRing>
      <Text style={{ flex: 1, color: p.ink, fontSize: 17 }}>{f.name}</Text>
      <Text style={{ color: p.link, fontWeight: '600' }}>
        {f.rest ? 'Rest day' : f.percent >= 100 ? 'Done' : f.percent <= 0 ? 'Not yet' : `${f.percent}%`}
      </Text>
    </View>
  );
}
function Week({ summary }: { summary: Summary }) {
  const p = usePaper(),
    still = useReducedMotion(),
    { width } = useWindowDimensions();
  const clock = useSharedValue(still ? 3700 : 0);
  const w = summary.week;
  const [point, setPoint] = useState<{ x: number; y: number }>();
  const [landed, setLanded] = useState(false);
  const balance = summary.balance;
  const full = !!balance && balance.balance >= balance.cap;
  useEffect(() => {
    if (!point || still) return;
    clock.value = withTiming(3700, { duration: 3700, easing: Easing.linear });
    const timer = setTimeout(() => setLanded(true), 3700);
    return () => clearTimeout(timer);
  }, [clock, point, still]);
  const dip = useAnimatedStyle(() => {
    const t = Math.max(0, Math.min(1, (clock.value - 2940) / 560));
    return { transform: [{ translateY: 8 * Math.sin(Math.PI * t) }, { rotate: '-3deg' }] };
  });
  if (!w) return summary.circleLoaded ? null : <Text style={{ color: p.muted }}>Getting your week...</Text>;
  return (
    <View style={{ gap: 10 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
        <Text style={{ ...hand, color: p.ink, fontSize: 27 }}>{weekTitle(w.days)}</Text>
        {balance && balance.cap > 0 && (
          <Text style={{ color: p.link }}>
            {balance.balance} of {balance.cap} freezes
          </Text>
        )}
      </View>
      <View
        style={{ flexDirection: 'row', gap: 5 }}
        onLayout={e => {
          const { width, y } = e.nativeEvent.layout;
          setPoint({ x: ((w.today + 0.5) * width) / 7, y: y + 14 });
        }}
      >
        {['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'].map((name, i) => {
          const d = w.days[i],
            today = w.today === i;
          const label =
            d === 'perfect'
              ? 'perfect'
              : d === 'notPerfect'
                ? 'not perfect'
                : d === 'rest'
                  ? 'nothing scheduled'
                  : today
                    ? 'still open'
                    : 'not yet';
          return (
            <Animated.View
              key={name}
              accessible
              accessibilityLabel={`${name}${today ? ', today' : ''}: ${label}`}
              style={[
                {
                  flex: 1,
                  height: 66,
                  alignItems: 'center',
                  justifyContent: 'center',
                  borderRadius: 9,
                  borderWidth: today ? 2.5 : 0,
                  borderColor: p.link,
                  backgroundColor: d === 'perfect' ? p.pop : p.glass,
                },
                today && dip,
              ]}
            >
              <Text style={{ color: p.ink }}>{name[0]}</Text>
              <Text style={{ ...hand, color: p.link, fontSize: 27 }}>
                {d === 'perfect' ? '✓' : d === 'notPerfect' ? '–' : d === 'rest' ? '·' : ''}
              </Text>
            </Animated.View>
          );
        })}
      </View>
      <Text style={{ color: p.ink, fontSize: 16 }}>{weekLine(w, full)}</Text>
      {point && <SheetFlight clock={clock} width={width - 32} x={point.x} y={point.y} />}
      <View pointerEvents="none" style={{ position: 'absolute', right: 0, top: -86 }}>
        <Wisp
          width={108}
          clip={landed && weekTitle(w.days) === 'Perfect week!' ? 'cheer' : 'daydream'}
          still={still}
          hide={['wingFar', 'bug', 'wingNear']}
        />
      </View>
    </View>
  );
}
function Details({
  controller,
  summary,
  section,
}: {
  controller: DashboardController;
  summary: Summary;
  section?: string;
}) {
  useSyncExternalStore(controller.subscribe, controller.snapshot);
  useSyncExternalStore(summary.subscribe, summary.snapshot);
  const nav = useNavigation(),
    p = usePaper(),
    { stakes } = useFeatures();
  const [all, setAll] = useState(false);
  const me = myMember(controller.plan),
    friends = summary.friends && circleOrder(summary.friends);
  const [circleTop, setCircleTop] = useState(0);
  const [scroll, setScroll] = useState<import('react').ComponentRef<typeof ScrollView> | null>(null);
  useEffect(() => {
    if (section === 'circle' && circleTop) scroll?.scrollTo({ y: circleTop, animated: false });
  }, [circleTop, scroll, section]);
  return (
    <>
      <Paper />
      <ScrollView ref={setScroll} contentContainerStyle={{ padding: 16, gap: 24, paddingBottom: 40 }}>
        {!all && (
          <>
            <Text style={{ ...hand, color: p.ink, fontSize: 32 }}>Your day</Text>
            <PaperCard padding={0} style={{ overflow: 'hidden' }}>
              <View
                style={{
                  position: 'absolute',
                  top: 0,
                  bottom: 0,
                  left: 0,
                  width: `${me.percent}%`,
                  backgroundColor: p.pop,
                }}
              />
              <View style={{ padding: 16 }}>
                <Text style={{ ...hand, fontSize: 36, color: p.ink }} numberOfLines={1} adjustsFontSizeToFit>
                  {me.rest ? 'Rest day' : me.percent === 100 ? 'All done!' : `${me.done} of ${me.counted} done`}
                </Text>
                <Text style={{ color: p.ink }}>
                  {me.rest
                    ? 'Nothing due today.'
                    : me.percent === 100
                      ? 'Rest up. See you tomorrow.'
                      : `${(me.counted ?? 0) - (me.done ?? 0)} to go today`}
                </Text>
              </View>
            </PaperCard>
            <Week summary={summary} />
          </>
        )}
        {(!summary.circleLoaded || friends) && (
          <View onLayout={e => setCircleTop(e.nativeEvent.layout.y)} style={{ gap: 12 }}>
            <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
              <Text style={{ ...hand, color: p.ink, fontSize: 27 }}>Your circle today</Text>
              {all ? (
                <GlassTextButton label="Back" onPressed={() => setAll(false)} />
              ) : (
                friends &&
                friends.length > 3 && (
                  <GlassTextButton label={`See all ${friends.length}`} onPressed={() => setAll(true)} />
                )
              )}
            </View>
            {!friends ? (
              <Text style={{ color: p.muted }}>Getting your friends...</Text>
            ) : !friends.length ? (
              <>
                <Text style={{ color: p.ink }}>Habits stick better with a friend.</Text>
                <PaperButton
                  label="Invite a friend"
                  onPressed={() => {
                    nav.pop();
                    nav.selectTab('friends');
                  }}
                />
              </>
            ) : (
              <PaperCard padding={16}>
                {all ? (
                  <>
                    <Friend f={me} />
                    {['Still going', 'All done', 'Rest day'].map((group, i) => {
                      const list = friends.filter(f => (f.rest ? 2 : f.percent >= 100 ? 1 : 0) === i);
                      return list.length ? (
                        <View key={group}>
                          <Text style={{ color: p.link, fontWeight: '600' }}>{group}</Text>
                          {list.map(f => (
                            <Friend key={f.name} f={f} />
                          ))}
                        </View>
                      ) : null;
                    })}
                  </>
                ) : (
                  <>
                    {friends.slice(0, 5).map(f => (
                      <Friend key={f.name} f={f} />
                    ))}
                    {friends.length > 5 && (
                      <GlassTextButton label={`+${friends.length - 5} more`} onPressed={() => setAll(true)} />
                    )}
                  </>
                )}
              </PaperCard>
            )}
            <Text style={{ color: p.muted }}>
              {stakes
                ? 'Friends see how many you finished. Never your habits or stakes.'
                : 'Friends see how many you finished. Never your habits.'}
            </Text>
          </View>
        )}
      </ScrollView>
    </>
  );
}
export function Day() {
  const params = useScreenParams<{ controller?: DashboardController; summary?: Summary; section?: string }>();
  return params.controller && params.summary ? (
    <Details controller={params.controller} summary={params.summary} section={params.section} />
  ) : null;
}
