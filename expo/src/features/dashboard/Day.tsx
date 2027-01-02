import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { type ReactNode, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import {
  BackHandler,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  useWindowDimensions,
  View,
} from 'react-native';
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
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { scheduleOnRN } from 'react-native-worklets';
import { useFeatures } from '../../session/hooks';
import { glassMotion, usePaper } from '../../theme';
import { PaperButton, SheetFlight, useNavigation, useReducedMotion, useScreenParams, Wisp } from '../../ui';
import {
  CardDay,
  Fill,
  Hand,
  HandTick,
  PopButton,
  Sheet,
  SheetSky,
  useSheetBottom,
  useSheetInk,
} from '../../ui/DaySheet';
import { useMotionEnabled } from '../../ui/motion';
import { Icon } from '../profile/icons';
import { type CircleMember, circleFriendLabel, circleOrder, myMember, weekLine, weekTitle } from './circleWeek';
import type { DashboardController } from './dashboardController';
import { butterflyRest, weekFlies } from './daySheetPlace';
import type { Summary } from './summary';

const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const hide = ['wingFar', 'bug', 'wingNear'];
function landingTap() {
  void impactAsync(ImpactFeedbackStyle.Light);
}

// The butterfly flies over the sheet's top edge. Android's sheet is clear and as high as its content, so the
// room for it is part of the sheet; an iPhone's sheet is not clear, and cuts it there.
const over = Platform.OS === 'android' ? 72 : 0;
const listWisp = { width: 190, height: (190 * 540) / 860 };
const noteLeaf = { borderRadius: 5, borderBottomRightRadius: 26 };
const words = { fontSize: 16, lineHeight: 21.6 };

function Handle() {
  return (
    <View
      style={{
        width: 32,
        height: 4,
        borderRadius: 2,
        opacity: 0.5,
        alignSelf: 'center',
        backgroundColor: useSheetInk().muted,
      }}
    />
  );
}

function Friend({ friend: f, wide, width }: { friend: CircleMember; wide?: boolean; width?: number }) {
  const p = usePaper();
  const ink = useSheetInk();
  const percent = f.rest ? 0 : Math.max(0, Math.min(100, f.percent));
  const quiet = percent === 0;
  return (
    <Sheet
      radius={{ borderRadius: 18 }}
      color={p.background}
      shadow="card"
      grain
      under={<Fill percent={percent} side={wide} />}
      style={{ height: 96, ...(width ? { width } : { flex: 1 }) }}
    >
      <View
        accessible
        accessibilityLabel={circleFriendLabel(f)}
        style={{ flex: 1, paddingHorizontal: 11, paddingTop: 10 }}
      >
        <Text numberOfLines={1} style={{ ...words, color: p.ink, fontWeight: '600' }}>
          {f.name}
        </Text>
        <View style={{ position: 'absolute', left: 11, bottom: 9 }}>
          <Hand size={quiet ? 21 : 26} color={quiet ? ink.muted : p.ink}>
            {f.rest ? 'Rest day' : percent >= 100 ? 'Done' : quiet ? 'Not yet' : `${percent}%`}
          </Hand>
        </View>
        {percent >= 100 && (
          <View style={{ position: 'absolute', right: 6, bottom: 10 }}>
            <HandTick size={25} />
          </View>
        )}
      </View>
    </Sheet>
  );
}

function Friends({ friends, open }: { friends: CircleMember[]; open: () => void }) {
  const p = usePaper();
  const ink = useSheetInk();
  const { stakes } = useFeatures();
  const count = friends.length;
  return (
    <>
      {count <= 3 ? (
        <View style={{ flexDirection: 'row', gap: 10, paddingHorizontal: 14, paddingTop: 9, paddingBottom: 12 }}>
          {friends.map(f => (
            <Friend key={f.name} friend={f} wide={count === 1} />
          ))}
        </View>
      ) : (
        <ScrollView
          horizontal
          showsHorizontalScrollIndicator={false}
          contentContainerStyle={{ paddingHorizontal: 14, paddingTop: 9, paddingBottom: 14, gap: 9 }}
        >
          {friends.slice(0, count > 6 ? 5 : count).map(f => (
            <Friend key={f.name} friend={f} width={93} />
          ))}
          {count > 6 && (
            <Pressable accessibilityRole="button" accessibilityLabel={`${count - 5} more friends`} onPress={open}>
              <Sheet
                radius={{ borderRadius: 18 }}
                dashed
                style={{ width: 93, height: 96, alignItems: 'center', justifyContent: 'center' }}
              >
                <Hand size={30}>{`+${count - 5}`}</Hand>
                <Text style={{ ...words, color: p.ink, fontWeight: '600' }}>more</Text>
              </Sheet>
            </Pressable>
          )}
        </ScrollView>
      )}
      <View style={{ flexDirection: 'row', gap: 8, paddingTop: 2, paddingHorizontal: 14 }}>
        <View style={{ paddingTop: 1 }}>
          <Icon name="lock" size={16} color={ink.muted} />
        </View>
        <Text style={{ flex: 1, color: ink.muted, fontSize: 14, lineHeight: 18.9 }}>
          {stakes
            ? 'Friends see how many you finished. Never your habits or stakes.'
            : 'Friends see how many you finished. Never your habits.'}
        </Text>
      </View>
    </>
  );
}

function Row({ friend: f }: { friend: CircleMember }) {
  const p = usePaper();
  const ink = useSheetInk();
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
      accessible
      accessibilityLabel={circleFriendLabel(f)}
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        height: 42,
        gap: 10,
        marginHorizontal: f.me ? 0 : 10,
        paddingHorizontal: f.me ? 10 : 0,
        backgroundColor: f.me ? p.pop : undefined,
        borderRadius: f.me ? 10 : 0,
      }}
    >
      {!f.me && (
        <Svg width="100%" height={1.5} style={{ position: 'absolute', bottom: 0, left: 0 }}>
          <Rect
            width="100%"
            height={1.5}
            y={0.75}
            fill="none"
            stroke={ink.sep}
            strokeWidth={1.5}
            strokeDasharray="4.5 3"
          />
        </Svg>
      )}
      <Hand size={25} style={{ flex: 1 }}>
        {f.name}
      </Hand>
      {!!label && (
        <Hand size={22} color={f.me ? p.ink : ink.muted}>
          {label}
        </Hand>
      )}
      {done && <HandTick size={24} />}
    </View>
  );
}

function FullList({ me, friends, close }: { me: CircleMember; friends: CircleMember[]; close: () => void }) {
  const p = usePaper();
  const { height } = useWindowDimensions();
  return (
    <View>
      <Sheet
        radius={noteLeaf}
        color={p.glass}
        shadow="low"
        grain
        style={{ paddingHorizontal: 10, paddingTop: 14, paddingBottom: 6 }}
      >
        <View style={{ maxHeight: Math.min(540, height * 0.85 - 20) }}>
          <View style={{ flexDirection: 'row', alignItems: 'center', paddingLeft: 10, paddingRight: 72 }}>
            <PopButton label="Back" onPress={close} />
            <View style={{ flex: 1 }}>
              <Handle />
            </View>
          </View>
          <View style={{ paddingHorizontal: 10, paddingTop: 8, paddingBottom: 6 }}>
            <Hand size={33}>Your circle today</Hand>
          </View>
          <View style={{ flexShrink: 1 }}>
            <ScrollView style={{ flexGrow: 0 }} contentContainerStyle={{ paddingBottom: 26 }}>
              <Row friend={me} />
              {['Still going', 'All done', 'Rest day'].map((group, i) => {
                const list = friends.filter(f => (f.rest ? 2 : f.percent >= 100 ? 1 : 0) === i);
                return list.length ? (
                  <View key={group}>
                    <Hand size={20} color={p.link} style={{ marginTop: 15, paddingHorizontal: 10 }}>
                      {group}
                    </Hand>
                    {list.map(f => (
                      <Row key={f.name} friend={f} />
                    ))}
                  </View>
                ) : null;
              })}
            </ScrollView>
            <Svg pointerEvents="none" width="100%" height={34} style={{ position: 'absolute', left: 0, bottom: 0 }}>
              <Defs>
                <LinearGradient id="end" x1="0" x2="0" y1="0" y2="1">
                  <Stop offset="0" stopColor={p.glass} stopOpacity={0} />
                  <Stop offset="1" stopColor={p.glass} />
                </LinearGradient>
              </Defs>
              <Rect width="100%" height="100%" fill="url(#end)" />
            </Svg>
          </View>
        </View>
      </Sheet>
      <View pointerEvents="none" style={{ position: 'absolute', right: 30, top: 26 - listWisp.height }}>
        <Wisp width={listWisp.width} clip="lookAround" hide={hide} />
      </View>
    </View>
  );
}

function Note({ children }: { children: ReactNode }) {
  return (
    <Sheet radius={noteLeaf} color={usePaper().glass} shadow="low" grain style={{ paddingTop: 11, paddingBottom: 13 }}>
      {children}
    </Sheet>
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
  const ink = useSheetInk();
  const still = useReducedMotion();
  const active = useMotionEnabled();
  const { height } = useWindowDimensions();
  const { bottom, pad, below } = useSheetBottom(30);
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
  const [weekTop, setWeekTop] = useState<number>();
  const [point, setPoint] = useState<{ x: number; y: number }>();
  const clock = useSharedValue(rest);
  // With the week there, the flight starts as soon as all is laid out: the sloth holds still from the first picture on.
  const [busy, setBusy] = useState(!still && !!week);
  const flown = useRef(false);
  const ready = !!week && !!point && weekTop !== undefined && row.width > 0;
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
  useEffect(() => {
    if (!showList) return;
    // Android's Back closes the list first, then the sheet.
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      switchList(false);
      return true;
    });
    return () => sub.remove();
  });
  useAnimatedReaction(
    () => !showList && weekFlies(clock.value, rest),
    (moving, previous) => {
      if (previous !== null && moving !== previous) scheduleOnRN(setBusy, moving);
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
    // After a cover it goes on from where it was.
    if (!flown.current) clock.value = 0;
    flown.current = true;
    const end = rest + 7300;
    clock.value = withSequence(
      withTiming(end, { duration: end - clock.value, easing: Easing.linear }),
      withRepeat(
        withSequence(withTiming(rest, { duration: 0 }), withTiming(end, { duration: 7300, easing: Easing.linear })),
        -1,
      ),
    );
    return () => cancelAnimation(clock);
  }, [active, ready, still, clock, rest]);

  const shut = (room: number) => <Pressable accessible={false} onPress={() => nav.pop()} style={{ height: room }} />;
  if (showList && friends)
    return (
      <Animated.View style={[{ paddingHorizontal: 10, paddingBottom: 14 + bottom }, body]}>
        {shut(listWisp.height - 26)}
        <FullList me={me} friends={friends} close={() => switchList(false)} />
      </Animated.View>
    );
  return (
    <Animated.View style={body}>
      {over > 0 && shut(over)}
      <View>
        <SheetSky below={below} />
        <Animated.ScrollView
          ref={scroll}
          style={{ flexGrow: 0, maxHeight: height * 0.85 }}
          scrollEventThrottle={16}
          onScrollBeginDrag={() => cancelAnimation(destination)}
          contentContainerStyle={{ paddingHorizontal: 10, paddingTop: 14, paddingBottom: pad }}
        >
          <Handle />
          <View style={{ marginHorizontal: 6 }}>
            <View style={{ height: 84, paddingTop: 32 }}>
              <Hand size={33}>Your day</Hand>
            </View>
            <Sheet
              radius={{ borderRadius: 22 }}
              color={p.glass}
              shadow="card"
              grain
              under={<Fill percent={me.percent} side />}
              style={{ height: 96, paddingHorizontal: 18, paddingTop: 15, gap: 3 }}
            >
              <Hand size={36}>
                {me.rest ? 'Rest day' : me.percent === 100 ? 'All done!' : `${me.done} of ${me.counted} done`}
              </Hand>
              <Text numberOfLines={1} style={{ ...words, color: p.ink }}>
                {me.rest
                  ? 'Nothing due today.'
                  : me.percent === 100
                    ? 'Rest up. See you tomorrow.'
                    : `${(me.counted ?? 0) - (me.done ?? 0)} to go today`}
              </Text>
            </Sheet>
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
              style={{ paddingHorizontal: 6, paddingTop: 17 }}
              onLayout={event => {
                const { y } = event.nativeEvent.layout;
                setWeekTop(y);
                if (section === 'week') setTarget(y);
              }}
            >
              <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
                <Hand size={27} style={{ flexShrink: 1 }}>
                  {title}
                </Hand>
                {balance && (
                  <View
                    style={{
                      flexDirection: 'row',
                      alignItems: 'center',
                      gap: 5,
                      paddingHorizontal: 9,
                      paddingVertical: 4,
                      backgroundColor: p.pop,
                      borderRadius: 9,
                    }}
                  >
                    <Icon name="snow" size={15} color={p.link} />
                    <Text style={{ color: p.ink, fontWeight: '600', fontSize: 14, lineHeight: 18.9 }}>
                      {balance.balance} of {balance.cap} freezes
                    </Text>
                  </View>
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
              <Text style={{ ...words, color: ink.muted }}>
                {week ? weekLine(week, !!balance && balance.balance >= balance.cap) : 'Getting your week...'}
              </Text>
            </View>
          )}
          {(!summary.circleLoaded || friends) && (
            <View
              style={{ paddingTop: 15 }}
              onLayout={e => {
                if (section === 'circle') setTarget(e.nativeEvent.layout.y);
              }}
            >
              <Note>
                <View
                  style={{
                    flexDirection: 'row',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    minHeight: 36,
                    paddingHorizontal: 14,
                  }}
                >
                  <Hand size={27}>Your circle today</Hand>
                  {friends && friends.length > 3 && (
                    <PopButton label={`See all ${friends.length}`} onPress={() => switchList(true)} />
                  )}
                </View>
                {!friends ? (
                  <>
                    <View
                      style={{ flexDirection: 'row', gap: 10, paddingHorizontal: 14, paddingTop: 9, paddingBottom: 12 }}
                    >
                      {[0, 1, 2].map(i => (
                        <Sheet key={i} radius={{ borderRadius: 18 }} dashed style={{ height: 96, flex: 1 }} />
                      ))}
                    </View>
                    <Text style={{ ...words, color: ink.muted, paddingHorizontal: 14 }}>Getting your friends...</Text>
                  </>
                ) : !friends.length ? (
                  <View style={{ paddingHorizontal: 14 }}>
                    <Text style={{ ...words, color: ink.muted, marginTop: 4, marginBottom: 14 }}>
                      Habits stick better with a friend.
                    </Text>
                    <PaperButton
                      label="Invite a friend"
                      icon={<Icon name="personAdd" />}
                      onPressed={() => {
                        nav.pop();
                        nav.selectTab('friends');
                      }}
                    />
                  </View>
                ) : (
                  <Friends friends={friends} open={() => switchList(true)} />
                )}
              </Note>
            </View>
          )}
        </Animated.ScrollView>
        {week && point && weekTop !== undefined && (
          <View pointerEvents="none" style={StyleSheet.absoluteFill}>
            <SheetFlight
              clock={clock}
              width={row.width + 32}
              {...butterflyRest(weekTop, row, point)}
              offset={offset}
              rest={rest}
            />
          </View>
        )}
      </View>
    </Animated.View>
  );
}
export function Day() {
  const params = useScreenParams<{ controller?: DashboardController; summary?: Summary; section?: string }>();
  return params.controller && params.summary ? (
    <Details controller={params.controller} summary={params.summary} section={params.section} />
  ) : null;
}
