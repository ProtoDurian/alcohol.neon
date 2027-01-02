import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { type ComponentRef, useEffect, useState } from 'react';
import { Image, Pressable, Text, useWindowDimensions, View } from 'react-native';
import { Pressable as GesturePressable } from 'react-native-gesture-handler';
import Animated, { Easing, FadeIn, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import Svg, { Circle, Path } from 'react-native-svg';
import { glassMotion, hand, usePaper } from '../../theme';
import {
  BadgeDot,
  GlassIconButton,
  Landing,
  ProgressRing,
  useNavigation,
  Wisp,
  WispBranch,
  type WispClip,
} from '../../ui';
import { usePressScale } from '../../ui/surfaces';
import type { VisitGreeting } from '../visit/visitController';
import { visitNumber, visitNumberSize } from '../visit/visitStreak';
import { Confetti } from './Celebration';
import { type CircleMember, circleFriendLabel, circleOrder, ringValue } from './circleWeek';
import { leftToGo, type TodayPlan } from './todayPlan';

const hide = ['branch0', 'branch1', 'branch2', 'bug', 'wingNear', 'wingFar'];
const PressTarget = Animated.createAnimatedComponent(GesturePressable);
let lastLanding: number | undefined;
function Friends({ friends, open }: { friends: CircleMember[]; open: () => void }) {
  const p = usePaper();
  const order = circleOrder(friends, true),
    shown = order.slice(0, order.length > 4 ? 3 : 4);
  const more = order.length - shown.length;
  return (
    <Pressable
      accessibilityRole="button"
      onPress={open}
      accessibilityLabel={`Your circle: ${order.length} friend${order.length === 1 ? '' : 's'}. ${shown.map(circleFriendLabel).join(', ')}${more ? `, and ${more} more` : ''}`}
      style={{ flexDirection: 'row', gap: 3, padding: 4, alignItems: 'center' }}
    >
      {shown.map(f => (
        <View
          key={f.name}
          style={{
            width: 26,
            height: 26,
            borderRadius: 13,
            alignItems: 'center',
            justifyContent: 'center',
            backgroundColor: f.rest ? 'transparent' : f.percent >= 100 ? p.pop : p.glass,
          }}
        >
          {f.rest ? (
            <Svg width={26} height={26}>
              <Circle
                cx={13}
                cy={13}
                r={12}
                strokeWidth={1.5}
                fill="none"
                stroke={p.dash}
                strokeDasharray={[4, 3.54]}
              />
            </Svg>
          ) : (
            <ProgressRing size={26} stroke={2.5} value={ringValue(f.percent)} track={`${p.accent}59`} />
          )}
          <Text style={{ position: 'absolute', color: f.rest ? p.muted : p.ink, fontSize: 11, fontWeight: '700' }}>
            {f.name[0]?.toUpperCase() ?? '?'}
          </Text>
        </View>
      ))}
      {more > 0 && <Text style={{ color: p.muted, fontSize: 12, fontWeight: '700' }}>+{more}</Text>}
    </Pressable>
  );
}
type Props = {
  clip?: WispClip;
  plan: TodayPlan;
  greeting: VisitGreeting | null;
  friends: CircleMember[] | null;
  dim: boolean;
  still: boolean;
  paused?: boolean;
  empty: boolean;
  party: boolean;
  visit: () => void;
  day: (section: string) => void;
  add: () => void;
  addLabel: string;
  unread: number;
  measure: () => void;
  takeoff: (target: ComponentRef<typeof View> | null) => void;
};
function useLanding(g: VisitGreeting | null, still: boolean) {
  const [count, setCount] = useState(g?.from ?? 0);
  const date = g?.streak.today.getTime();
  const [flying, setFlying] = useState(false);
  useEffect(() => {
    if (!g) return;
    if (g.counted || date === lastLanding) {
      setCount(g.count);
      setFlying(false);
      return;
    }
    lastLanding = date;
    setCount(still ? g.count : g.from);
    if (still) {
      void impactAsync(ImpactFeedbackStyle.Light);
      return;
    }
    setFlying(true);
    const countTimer = setTimeout(() => setCount(g.count), 2400);
    const timer = setTimeout(() => {
      setFlying(false);
      void impactAsync(ImpactFeedbackStyle.Light);
    }, 2500);
    return () => {
      clearTimeout(countTimer);
      clearTimeout(timer);
    };
  }, [g, still, date]);
  return { count, flying, date };
}

export function VisitCard({ g, visit, still }: { g: VisitGreeting; visit: () => void; still: boolean }) {
  const press = usePressScale(0.98);
  const p = usePaper();
  const { count, flying, date } = useLanding(g, still);
  const [width, setWidth] = useState(0);
  const [mark, setMark] = useState({ x: 0, y: 0 });
  const [rowTop, setRowTop] = useState(0);
  const subtitle = g.subtitle(new Date().getHours());
  return (
    <PressTarget
      onPressIn={press.onPressIn}
      onPressOut={press.onPressOut}
      accessibilityRole="button"
      accessibilityHint="Opens your visit streak"
      accessibilityLabel={`${g.legend}, ${visitNumber(g.count)} ${g.count === 1 ? 'day' : 'days'}. ${subtitle}`}
      onPress={visit}
      style={[{ marginTop: 10, minHeight: 98, paddingLeft: 4, paddingTop: 6, paddingRight: 130, gap: 4 }, press.motion]}
      onLayout={e => setWidth(e.nativeEvent.layout.width)}
    >
      <Text numberOfLines={1} style={{ fontSize: 15, fontWeight: '600', color: p.link }}>
        {g.legend}
      </Text>
      <View
        style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}
        onLayout={e => setRowTop(e.nativeEvent.layout.y)}
      >
        <View style={{ flexShrink: 1 }}>
          <Text
            numberOfLines={1}
            adjustsFontSizeToFit
            style={{ ...hand, fontSize: visitNumberSize(g.count, 'card'), opacity: 0 }}
          >
            {visitNumber(g.count)} {g.count === 1 ? 'day' : 'days'}
          </Text>
          <Text
            numberOfLines={1}
            adjustsFontSizeToFit
            style={{
              ...hand,
              fontSize: visitNumberSize(g.count, 'card'),
              color: p.ink,
              position: 'absolute',
              left: 0,
              top: 0,
            }}
          >
            {visitNumber(count)} {count === 1 ? 'day' : 'days'}
          </Text>
        </View>
        <View
          style={{ width: 36, height: 31 }}
          onLayout={e => setMark({ x: e.nativeEvent.layout.x + 22, y: e.nativeEvent.layout.y + 13.5 })}
        />
      </View>
      <Text numberOfLines={1} style={{ color: p.ink, fontSize: 14, lineHeight: 18 }}>
        {subtitle}
      </Text>
      {width > 0 && mark.x > 0 && (
        <Landing key={date} width={width} still={still || !flying} card={{ x: mark.x, y: rowTop + mark.y }} />
      )}
    </PressTarget>
  );
}

export function TodayTop({
  clip,
  plan,
  greeting: g,
  friends,
  dim,
  still,
  paused,
  empty,
  party,
  visit,
  day,
  add,
  addLabel,
  unread,
  measure,
  takeoff,
}: Props) {
  const { width } = useWindowDimensions(),
    p = usePaper(),
    nav = useNavigation();
  const [waited, setWaited] = useState(false);
  const visitPress = usePressScale(0.96, '1.5deg');
  const dayPress = usePressScale(0.96, '-1.5deg');
  const revealed = !!g || waited;
  const opacity = useSharedValue(0);
  const reveal = useAnimatedStyle(() => ({ opacity: opacity.value }));
  useEffect(() => {
    if (revealed) opacity.value = withTiming(1, { duration: still ? 0 : glassMotion.fast, easing: Easing.linear });
  }, [opacity, revealed, still]);
  const { count, flying, date } = useLanding(empty ? null : g, still);
  useEffect(() => {
    const timer = setTimeout(() => setWaited(true), 1500);
    return () => clearTimeout(timer);
  }, []);
  const left = plan.todo.length,
    total = plan.scheduled,
    win = total > 0 && left === 0;
  const wispLeft = -27 + (width - 390) / 2;
  const label =
    total === 0 ? 'Nothing due today' : win ? 'All done today' : `${left} habit${left === 1 ? '' : 's'} left today`;
  const sign = {
    backgroundColor: win ? (p.dark ? '#294664' : '#d1edfb') : p.glass,
    borderRadius: 13,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: 8,
    boxShadow: '0px 3px 7px #14304a40',
  } as const;
  return (
    <>
      <View
        style={{
          height: empty ? 52 : 44,
          marginTop: empty ? 0 : 6,
          paddingLeft: empty ? 16 : 20,
          paddingRight: empty ? 10 : 16,
          flexDirection: 'row',
          alignItems: 'center',
          gap: empty ? 5 : 8,
        }}
      >
        <Text
          accessibilityRole="header"
          style={{
            fontSize: empty ? 21 : 32,
            letterSpacing: empty ? -0.7 : 0,
            fontWeight: '700',
            color: p.ink,
            flex: 1,
          }}
          onLongPress={measure}
        >
          Today
        </Text>
        {!empty && friends?.length ? (
          <View pointerEvents={dim ? 'none' : 'auto'} style={{ opacity: dim ? 0.55 : 1 }}>
            <Friends friends={friends} open={() => day('circle')} />
          </View>
        ) : null}
        <GlassIconButton
          label="Inbox"
          onTap={() => nav.push('inbox')}
          icon={
            <View>
              <Svg
                width={24}
                height={24}
                stroke={p.ink}
                fill="none"
                strokeWidth={2}
                strokeLinejoin="round"
                strokeLinecap="round"
              >
                <Path d="M5 17H19L17 14V9A5 5 0 0 0 7 9V14L5 17M10 20Q12 22 14 20" />
              </Svg>
              {unread > 0 && (
                <View style={{ position: 'absolute', right: 0, top: 0 }}>
                  <BadgeDot label="Unread" />
                </View>
              )}
            </View>
          }
        />
        {empty && (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={addLabel}
            onPress={add}
            style={{ height: 48, width: 48, alignItems: 'center', justifyContent: 'center' }}
          >
            <Text style={{ fontSize: 26, color: p.accent }}>+</Text>
          </Pressable>
        )}
      </View>
      {!empty && (
        <Animated.View style={[{ height: 176 }, reveal]}>
          <View pointerEvents="none" style={{ position: 'absolute', top: -6 }}>
            <WispBranch wispLeft={wispLeft} wispWidth={284} />
          </View>
          <View pointerEvents="none" style={{ position: 'absolute', top: -6, left: wispLeft }}>
            <Wisp
              width={284}
              still={still}
              paused={paused || !revealed}
              clip={clip ?? (win ? 'hangNap' : 'swing')}
              hide={!clip || clip === 'climb' || clip === 'swing' || clip === 'hangNap' ? hide : undefined}
            />
          </View>
          <Svg width={124} height={112} style={{ position: 'absolute', right: 14, top: 27 }}>
            <Path
              stroke={p.dash}
              strokeWidth={2}
              strokeLinecap="round"
              d={g ? 'M22 0L20 36M102 0L104 36M34 90V112M90 90V112' : 'M34 0V112M90 0V112'}
            />
          </Svg>
          {g && (
            <>
              <PressTarget
                onPressIn={visitPress.onPressIn}
                onPressOut={visitPress.onPressOut}
                entering={still ? undefined : FadeIn.duration(glassMotion.fast).easing(Easing.linear)}
                onPress={visit}
                accessibilityLabel={`Visit streak, day ${visitNumber(g.count)}`}
                accessibilityHint="Opens your visit streak"
                style={[
                  sign,
                  visitPress.motion,
                  {
                    position: 'absolute',
                    top: 60,
                    right: 14,
                    width: 124,
                    height: 58,
                  },
                ]}
              >
                <Image
                  source={require('../../../assets/grain.png')}
                  resizeMode="repeat"
                  style={{ position: 'absolute', width: '100%', height: '100%', opacity: 0.4, borderRadius: 13 }}
                />
                <Text numberOfLines={1} adjustsFontSizeToFit style={{ ...hand, fontSize: 34, color: p.ink }}>
                  Day {visitNumber(count)}
                </Text>
              </PressTarget>
              <Landing key={date} width={width} still={still || !flying} />
            </>
          )}
          <PressTarget
            onPressIn={dayPress.onPressIn}
            onPressOut={dayPress.onPressOut}
            onPress={() => day('top')}
            disabled={dim}
            accessibilityLabel={label}
            accessibilityHint="Opens your day"
            style={[
              sign,
              dayPress.motion,
              {
                position: 'absolute',
                right: 22,
                top: 130,
                width: 106,
                height: 34,
                opacity: dim ? 0.55 : 1,
              },
            ]}
          >
            <Image
              source={require('../../../assets/grain.png')}
              resizeMode="repeat"
              style={{ position: 'absolute', width: '100%', height: '100%', opacity: 0.4, borderRadius: 13 }}
            />
            <View ref={takeoff} collapsable={false}>
              <Text numberOfLines={1} adjustsFontSizeToFit style={{ ...hand, fontSize: 22, color: p.ink }}>
                {leftToGo(left, total, !!g && g.count === 1 && g.streak.best <= 1)}
              </Text>
            </View>
          </PressTarget>
          {party && !still && <Confetti />}
        </Animated.View>
      )}
    </>
  );
}
