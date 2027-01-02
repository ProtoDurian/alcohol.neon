import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Pressable, ScrollView, Text, View } from 'react-native';
import Animated, {
  cancelAnimation,
  Easing,
  scrollTo,
  useAnimatedReaction,
  useAnimatedRef,
  useAnimatedStyle,
  useScrollOffset,
  useSharedValue,
  withRepeat,
  withSequence,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';
import { useFeatures } from '../../session/hooks';
import { glassMotion, hand, usePaper } from '../../theme';
import {
  GlassTextButton,
  Paper,
  PaperButton,
  PaperCard,
  SheetFlight,
  useNavigation,
  useReducedMotion,
  useScreenParams,
  Wisp,
} from '../../ui';
import { CardDay, Fill, HandTick } from '../../ui/DaySheet';
import { useMotionEnabled } from '../../ui/motion';
import { type CircleMember, circleFriendLabel, circleOrder, myMember, weekLine, weekTitle } from './circleWeek';
import type { DashboardController } from './dashboardController';
import type { Summary } from './summary';

const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const hide = ['wingFar', 'bug', 'wingNear'];
function landingTap() {
  void impactAsync(ImpactFeedbackStyle.Light);
}

const handle = { width: 32, height: 4, borderRadius: 2, opacity: 0.5, alignSelf: 'center' } as const;
const note = {
  borderRadius: 5,
  borderBottomRightRadius: 26,
  marginTop: 15,
  paddingVertical: 12,
  paddingHorizontal: 14,
};
const ghost = { height: 96, borderRadius: 18, borderWidth: 1, borderStyle: 'dashed' } as const;

function Friends({ friends, open }: { friends: CircleMember[]; open: () => void }) {
  const p = usePaper();
  const { stakes } = useFeatures();
  const muted = p.dark ? '#ddd3c8' : '#6f5747';
  const count = friends.length;
  const cards = friends.slice(0, count > 6 ? 5 : count).map(f => {
    const quiet = f.rest || f.percent <= 0;
    return (
      <PaperCard
        key={f.name}
        padding={0}
        style={{
          height: 96,
          borderRadius: 18,
          overflow: 'hidden',
          backgroundColor: p.background,
          ...(count > 3 ? { width: 93 } : { flex: 1 }),
        }}
      >
        <Fill percent={f.rest ? 0 : f.percent} side={count === 1} />
        <View
          accessible
          accessibilityLabel={circleFriendLabel(f)}
          style={{ flex: 1, paddingHorizontal: 11, paddingTop: 10, paddingBottom: 9, justifyContent: 'space-between' }}
        >
          <Text numberOfLines={1} style={{ fontSize: 16, color: p.ink, fontWeight: '600' }}>
            {f.name}
          </Text>
          <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
            <Text
              numberOfLines={1}
              adjustsFontSizeToFit
              style={{ ...hand, color: quiet ? muted : p.ink, fontSize: quiet ? 21 : 26 }}
            >
              {f.rest ? 'Rest day' : f.percent >= 100 ? 'Done' : quiet ? 'Not yet' : `${f.percent}%`}
            </Text>
            {!quiet && f.percent >= 100 && <HandTick size={25} />}
          </View>
        </View>
      </PaperCard>
    );
  });
  return (
    <>
      {count <= 3 ? (
        <View style={{ flexDirection: 'row', gap: 10, marginVertical: 10 }}>{cards}</View>
      ) : (
        <ScrollView
          horizontal
          showsHorizontalScrollIndicator={false}
          style={{ marginHorizontal: -14 }}
          contentContainerStyle={{ paddingHorizontal: 14, paddingTop: 9, paddingBottom: 14, gap: 9 }}
        >
          {cards}
          {count > 6 && (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={`${count - 5} more friends`}
              onPress={open}
              style={{ ...ghost, width: 93, alignItems: 'center', justifyContent: 'center', borderColor: p.dash }}
            >
              <Text style={{ ...hand, color: p.ink, fontSize: 30 }}>+{count - 5}</Text>
              <Text style={{ color: p.ink, fontWeight: '600' }}>more</Text>
            </Pressable>
          )}
        </ScrollView>
      )}
      <Text style={{ color: muted, fontSize: 14, lineHeight: 19 }}>
        {stakes
          ? 'Friends see how many you finished. Never your habits or stakes.'
          : 'Friends see how many you finished. Never your habits.'}
      </Text>
    </>
  );
}

function FullList({ me, friends, close }: { me: CircleMember; friends: CircleMember[]; close: () => void }) {
  const p = usePaper();
  function row(f: CircleMember) {
    const done = !f.rest && f.percent >= 100;
    const label = f.me
      ? f.rest
        ? 'rest day'
        : `${f.done} of ${f.counted}`
      : f.rest || done
        ? ''
        : f.percent <= 0
          ? 'not yet'
          : `${f.percent}%`;
    return (
      <View
        key={f.name}
        accessible
        accessibilityLabel={circleFriendLabel(f)}
        style={{
          flexDirection: 'row',
          alignItems: 'center',
          height: 42,
          gap: 10,
          paddingHorizontal: 10,
          backgroundColor: f.me ? p.pop : undefined,
          borderRadius: f.me ? 10 : 0,
          borderBottomWidth: f.me ? 0 : 1,
          borderColor: p.dash,
          borderStyle: 'dashed',
        }}
      >
        <Text numberOfLines={1} style={{ ...hand, color: p.ink, fontSize: 25, flex: 1 }}>
          {f.name}
        </Text>
        <Text style={{ ...hand, color: f.me ? p.ink : p.muted, fontSize: 22 }}>{label}</Text>
        {done && <HandTick size={24} />}
      </View>
    );
  }
  return (
    <PaperCard color={p.glass} style={note} padding={0}>
      <View style={{ flexDirection: 'row', alignItems: 'center' }}>
        <GlassTextButton label="Back" onPressed={close} />
        <View style={{ ...handle, backgroundColor: p.muted, position: 'absolute', left: '50%', marginLeft: -16 }} />
      </View>
      <Text style={{ ...hand, color: p.ink, fontSize: 33, marginVertical: 6 }}>Your circle today</Text>
      {row(me)}
      {['Still going', 'All done', 'Rest day'].map((group, i) => {
        const list = friends.filter(f => (f.rest ? 2 : f.percent >= 100 ? 1 : 0) === i);
        return list.length ? (
          <View key={group}>
            <Text style={{ ...hand, color: p.link, fontSize: 20, marginTop: 15, paddingHorizontal: 10 }}>{group}</Text>
            {list.map(row)}
          </View>
        ) : null;
      })}
    </PaperCard>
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
  const nav = useNavigation();
  const p = usePaper();
  const still = useReducedMotion();
  const active = useMotionEnabled();
  const bottom = useSafeAreaInsets().bottom;
  const muted = p.dark ? '#ddd3c8' : '#6f5747';
  const [all, setAll] = useState(false);
  const me = myMember(controller.plan);
  const order = useRef<string[]>([]);
  const friends = summary.friends && circleOrder(summary.friends);
  useEffect(() => {
    if (friends && !order.current.length) order.current = friends.map(f => f.name);
  }, [friends]);
  if (friends && order.current.length) {
    const position = (name: string) => {
      const i = order.current.indexOf(name);
      return i < 0 ? order.current.length : i;
    };
    friends.sort((a, b) => position(a.name) - position(b.name));
  }
  const [target, setTarget] = useState(0);
  const scrolled = useRef(false);
  const scroll = useAnimatedRef<ScrollView>();
  const offset = useScrollOffset(scroll);
  const destination = useSharedValue(0);
  useAnimatedReaction(
    () => destination.value,
    (y, previous) => {
      if (y !== previous && y > 0) scrollTo(scroll, 0, y, false);
    },
  );
  useEffect(() => {
    if (!target || scrolled.current) return;
    scrolled.current = true;
    destination.value = still
      ? target
      : withTiming(target, { duration: 250, easing: Easing.bezier(0.215, 0.61, 0.355, 1) });
  }, [target, still, destination]);
  const week = summary.week;
  const title = week ? weekTitle(week.days) : 'Your week';
  const perfect = title === 'Perfect week!';
  const rest = perfect ? 4400 : 3700;
  const balance = summary.balance && summary.balance.cap > 0 ? summary.balance : null;
  const [row, setRow] = useState({ x: 0, y: 0, width: 0 });
  const [point, setPoint] = useState<{ x: number; y: number }>();
  const clock = useSharedValue(rest);
  const [busy, setBusy] = useState(false);
  const flown = useRef(false);
  const ready = !!week && !!point && row.width > 0;
  const showList = all && !!friends;
  const swap = useSharedValue(1);
  const body = useAnimatedStyle(() => ({
    opacity: 0.4 + 0.6 * swap.value,
    transform: [{ translateY: 40 * (1 - swap.value) }],
  }));
  function switchList(open: boolean) {
    if (!still) {
      swap.value = 0;
      swap.value = withTiming(1, { duration: 260, easing: Easing.bezier(...glassMotion.curve) });
    }
    setAll(open);
  }
  useAnimatedReaction(
    () => !showList && (clock.value < rest || clock.value > rest + 6000),
    (moving, previous) => {
      if (moving !== previous) scheduleOnRN(setBusy, moving);
    },
  );
  useAnimatedReaction(
    () => clock.value,
    (ms, previous) => {
      if (previous !== null && previous < 3000 && ms >= 3000 && !still) scheduleOnRN(landingTap);
    },
  );
  useEffect(() => {
    if (!ready || !active) return;
    if (still) {
      flown.current = true;
      clock.value = rest;
      return;
    }
    const first = !flown.current;
    flown.current = true;
    clock.value = first ? 0 : rest;
    const end = rest + 7300;
    clock.value = withSequence(
      withTiming(end, { duration: first ? end : 7300, easing: Easing.linear }),
      withRepeat(
        withSequence(withTiming(rest, { duration: 0 }), withTiming(end, { duration: 7300, easing: Easing.linear })),
        -1,
      ),
    );
    return () => cancelAnimation(clock);
  }, [active, ready, still, clock, rest]);

  return (
    <>
      <Paper />
      <Animated.View style={[{ flex: 1 }, body]}>
        <Animated.ScrollView
          ref={scroll}
          scrollEventThrottle={16}
          onScrollBeginDrag={() => cancelAnimation(destination)}
          contentContainerStyle={{ paddingHorizontal: 10, paddingTop: 14, paddingBottom: Math.max(30, bottom + 8) }}
        >
          {showList && friends ? (
            <View key="list">
              <FullList me={me} friends={friends} close={() => switchList(false)} />
            </View>
          ) : (
            <View key="day">
              <View style={{ ...handle, backgroundColor: muted }} />
              <View style={{ marginHorizontal: 6 }}>
                <Text style={{ ...hand, color: p.ink, fontSize: 33, height: 84, paddingTop: 32 }}>Your day</Text>
                <PaperCard color={p.glass} padding={0} style={{ height: 96, borderRadius: 22, overflow: 'hidden' }}>
                  <Fill percent={me.percent} side />
                  <View style={{ paddingHorizontal: 18, paddingTop: 15, gap: 3 }}>
                    <Text style={{ ...hand, fontSize: 36, color: p.ink }} numberOfLines={1} adjustsFontSizeToFit>
                      {me.rest ? 'Rest day' : me.percent === 100 ? 'All done!' : `${me.done} of ${me.counted} done`}
                    </Text>
                    <Text numberOfLines={1} style={{ color: p.ink, fontSize: 16 }}>
                      {me.rest
                        ? 'Nothing due today.'
                        : me.percent === 100
                          ? 'Rest up. See you tomorrow.'
                          : `${(me.counted ?? 0) - (me.done ?? 0)} to go today`}
                    </Text>
                  </View>
                </PaperCard>
                <View pointerEvents="none" style={{ position: 'absolute', right: 6, top: 106 - (184 * 540) / 860 }}>
                  <Wisp
                    width={184}
                    clip={!week && !summary.circleLoaded ? 'crawlNap' : 'lookAround'}
                    paused={busy}
                    hide={hide}
                  />
                </View>
              </View>
              {(!summary.circleLoaded || week) && (
                <View
                  style={{ marginHorizontal: 6, marginTop: 17 }}
                  onLayout={event => {
                    if (section === 'week') setTarget(event.nativeEvent.layout.y + 14);
                  }}
                >
                  <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
                    <Text
                      numberOfLines={1}
                      adjustsFontSizeToFit
                      style={{ ...hand, color: p.ink, fontSize: 27, flexShrink: 1 }}
                    >
                      {title}
                    </Text>
                    {balance && (
                      <Text
                        style={{
                          color: p.ink,
                          fontWeight: '600',
                          fontSize: 14,
                          paddingHorizontal: 9,
                          paddingVertical: 4,
                          backgroundColor: p.pop,
                          borderRadius: 9,
                        }}
                      >
                        <Text style={{ color: p.link }}>❄ </Text>
                        {balance.balance} of {balance.cap} freezes
                      </Text>
                    )}
                  </View>
                  <View
                    style={{
                      flexDirection: 'row',
                      justifyContent: 'space-between',
                      alignItems: 'flex-end',
                      height: 64,
                      marginVertical: 9,
                    }}
                    onLayout={e => setRow(e.nativeEvent.layout)}
                  >
                    {days.map((name, i) => (
                      <CardDay
                        key={name}
                        name={name}
                        state={week?.days[i]}
                        today={week?.today === i}
                        clock={clock}
                        hop={perfect && week ? (i > week.today ? i - 1 : i) : undefined}
                        place={(x, y) => setPoint({ x, y })}
                      />
                    ))}
                  </View>
                  <Text style={{ color: muted, fontSize: 16 }}>
                    {week ? weekLine(week, !!balance && balance.balance >= balance.cap) : 'Getting your week...'}
                  </Text>
                </View>
              )}
              {(!summary.circleLoaded || friends) && (
                <View
                  onLayout={e => {
                    if (section === 'circle') setTarget(e.nativeEvent.layout.y + 14);
                  }}
                >
                  <PaperCard color={p.glass} padding={0} style={note}>
                    <View
                      style={{
                        flexDirection: 'row',
                        alignItems: 'center',
                        justifyContent: 'space-between',
                        minHeight: 36,
                      }}
                    >
                      <Text style={{ ...hand, color: p.ink, fontSize: 27 }}>Your circle today</Text>
                      {friends && friends.length > 3 && (
                        <GlassTextButton label={`See all ${friends.length}`} onPressed={() => switchList(true)} />
                      )}
                    </View>
                    {!friends ? (
                      <>
                        <View style={{ flexDirection: 'row', gap: 10, marginVertical: 10 }}>
                          {[0, 1, 2].map(i => (
                            <View key={i} style={{ ...ghost, flex: 1, borderColor: p.dash }} />
                          ))}
                        </View>
                        <Text style={{ color: muted, fontSize: 16 }}>Getting your friends...</Text>
                      </>
                    ) : !friends.length ? (
                      <>
                        <Text style={{ color: muted, fontSize: 16, marginTop: 4, marginBottom: 14 }}>
                          Habits stick better with a friend.
                        </Text>
                        <PaperButton
                          label="Invite a friend"
                          onPressed={() => {
                            nav.pop();
                            nav.selectTab('friends');
                          }}
                        />
                      </>
                    ) : (
                      <Friends friends={friends} open={() => switchList(true)} />
                    )}
                  </PaperCard>
                </View>
              )}
            </View>
          )}
        </Animated.ScrollView>
        {!showList && week && point && (
          <View pointerEvents="none" style={{ position: 'absolute', top: 0, left: 0 }}>
            <SheetFlight
              clock={clock}
              width={row.width + 32}
              x={10 + row.x + point.x}
              y={14 + row.y + point.y}
              offset={offset}
              rest={rest}
            />
          </View>
        )}
      </Animated.View>
    </>
  );
}
export function Day() {
  const params = useScreenParams<{ controller?: DashboardController; summary?: Summary; section?: string }>();
  return params.controller && params.summary ? (
    <Details controller={params.controller} summary={params.summary} section={params.section} />
  ) : null;
}
