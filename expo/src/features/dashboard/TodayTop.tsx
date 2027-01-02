import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { type ComponentRef, useCallback, useEffect, useState } from 'react';
import { Pressable, Text, useWindowDimensions, View } from 'react-native';
import { Pressable as GesturePressable } from 'react-native-gesture-handler';
import Animated, { Easing, FadeIn, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import Svg, { Circle, Path } from 'react-native-svg';
import { glassMotion, usePaper } from '../../theme';
import {
  BadgeDot,
  GlassIconButton,
  Landing,
  LandingMark,
  type LandingPhase,
  ProgressRing,
  useNavigation,
  useWispReady,
  Wisp,
  WispBranch,
  type WispClip,
} from '../../ui';
import { Hand, Sheet } from '../../ui/DaySheet';
import { branchLanding } from '../../ui/landing';
import { usePressScale } from '../../ui/surfaces';
import { Icon } from '../profile/icons';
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
/** The day's landing: it plays once a day, on the first open which counts the visit. */
function useLanding(g: VisitGreeting | null, still: boolean) {
  const date = g?.streak.today.getTime();
  const first = () => ({ date, fresh: !!g && !g.counted && date !== lastLanding });
  const [day, setDay] = useState(first);
  const [phase, setPhase] = useState<LandingPhase>('flying');
  // A new day is known before it is drawn, so the old count never shows at rest.
  if (day.date !== date) {
    setDay(first);
    setPhase('flying');
  }
  const { fresh } = day;
  const flying = fresh && !still && phase !== 'landed';
  useEffect(() => {
    if (!fresh) return;
    lastLanding = day.date;
    if (still) void impactAsync(ImpactFeedbackStyle.Light);
  }, [fresh, day.date, still]);
  const onPhase = useCallback((next: LandingPhase) => {
    setPhase(next);
    if (next === 'landed') void impactAsync(ImpactFeedbackStyle.Light);
  }, []);
  return { count: g ? (flying && phase === 'flying' ? g.from : g.count) : 0, flying, date, onPhase };
}

const days = (n: number) => `${visitNumber(n)} ${n === 1 ? 'day' : 'days'}`;
export function VisitCard({ g, visit, still }: { g: VisitGreeting; visit: () => void; still: boolean }) {
  const press = usePressScale(0.98);
  const p = usePaper();
  const { count, flying, date, onPhase } = useLanding(g, still);
  const [card, setCard] = useState({ width: 0, height: 0 });
  const [mark, setMark] = useState({ x: 0, y: 0 });
  const [rowTop, setRowTop] = useState(0);
  const subtitle = g.subtitle(new Date().getHours());
  const number = {
    size: visitNumberSize(g.count, 'card'),
    gap: -9.5,
    adjustsFontSizeToFit: true,
  };
  const line = { lineHeight: 36.5, letterSpacing: -0.5 };
  return (
    <PressTarget
      onPressIn={press.onPressIn}
      onPressOut={press.onPressOut}
      accessibilityRole="button"
      accessibilityHint="Opens your visit streak"
      accessibilityLabel={`${g.legend}, ${days(g.count)}. ${subtitle}`}
      onPress={visit}
      style={[{ marginTop: 10, minHeight: 98, paddingLeft: 4, paddingTop: 6, paddingRight: 130, gap: 4 }, press.motion]}
      onLayout={e => setCard(e.nativeEvent.layout)}
    >
      <Text numberOfLines={1} style={{ fontSize: 15, lineHeight: 21.4, fontWeight: '600', color: p.link }}>
        {g.legend}
      </Text>
      <View
        style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}
        onLayout={e => setRowTop(e.nativeEvent.layout.y)}
      >
        {/* As wide as the new count, so the butterfly never moves when it steps. */}
        <View style={{ flexShrink: 1, transform: [{ translateY: -2 }] }}>
          <Hand {...number} style={[line, { opacity: 0 }]}>
            {days(g.count)}
          </Hand>
          <Hand {...number} style={[line, { position: 'absolute', left: 0, top: 0 }]}>
            {days(count)}
          </Hand>
        </View>
        <View onLayout={e => setMark(e.nativeEvent.layout)}>
          <LandingMark size={36} hidden={flying} />
        </View>
      </View>
      <Text numberOfLines={1} style={{ color: p.ink, fontSize: 14, lineHeight: 18 }}>
        {subtitle}
      </Text>
      {flying && card.width > 0 && mark.x > 0 && (
        <Landing
          key={date}
          size={36}
          box={{ x: 0, y: 0, width: card.width, height: card.height }}
          from={{ x: card.width - 40, y: card.height / 2 }}
          to={{ x: mark.x + 18, y: rowTop + mark.y + 13.5 }}
          onPhase={onPhase}
        />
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
  const ready = useWispReady();
  const revealed = ready && (!!g || waited);
  const opacity = useSharedValue(Number(!!g));
  const reveal = useAnimatedStyle(() => ({ opacity: opacity.value }));
  useEffect(() => {
    if (revealed) opacity.value = g || still ? 1 : withTiming(1, { duration: glassMotion.fast, easing: Easing.linear });
  }, [opacity, revealed, still, g]);
  const { count, flying, date, onPhase } = useLanding(empty ? null : g, still);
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
  const sign = win ? (p.dark ? '#294664' : '#d1edfb') : p.glass;
  const paper = { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 8 } as const;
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
          numberOfLines={1}
          adjustsFontSizeToFit
          // Flutter's FittedBox: very large text stops at the height of the row.
          maxFontSizeMultiplier={empty ? 48 / 26.7 : 44 / 39.1}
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
          <View collapsable={false} pointerEvents={dim ? 'none' : 'auto'} style={{ opacity: dim ? 0.55 : 1 }}>
            <Friends friends={friends} open={() => day('circle')} />
          </View>
        ) : null}
        <GlassIconButton
          label="Inbox"
          onTap={() => nav.push('inbox')}
          icon={
            <View>
              <Icon name="bellRound" />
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
            <Icon name="addRound" size={25} color={p.accent} />
          </Pressable>
        )}
      </View>
      {!empty && (
        <Animated.View style={[{ height: 176 }, reveal]}>
          <View pointerEvents="none" style={{ position: 'absolute', top: -6 }}>
            <WispBranch wispLeft={wispLeft} wispWidth={284} />
          </View>
          {/* Today's top is painted over the list, as in Flutter. The measuring page's poses are higher: cut them there. */}
          <View
            pointerEvents="none"
            style={{
              position: 'absolute',
              top: -106,
              left: 0,
              right: 0,
              height: 282,
              paddingTop: 100,
              overflow: clip ? 'hidden' : 'visible',
            }}
          >
            <View style={{ marginLeft: wispLeft }}>
              <Wisp
                width={284}
                still={still}
                paused={paused}
                clip={clip ?? (win ? 'hangNap' : 'swing')}
                hide={!clip || clip === 'climb' || clip === 'swing' || clip === 'hangNap' ? hide : undefined}
              />
            </View>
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
                // Only a sign later than the branch fades in; else it hangs there from the start.
                entering={still || !waited ? undefined : FadeIn.duration(glassMotion.fast).easing(Easing.linear)}
                onPress={visit}
                accessibilityLabel={`Visit streak, day ${visitNumber(g.count)}`}
                accessibilityHint="Opens your visit streak"
                style={[visitPress.motion, { position: 'absolute', top: 60, right: 14, width: 124, height: 58 }]}
              >
                <Sheet radius={{ borderRadius: 13 }} color={sign} shadow="card" style={paper}>
                  <Hand size={34} adjustsFontSizeToFit>{`Day ${visitNumber(count)}`}</Hand>
                </Sheet>
                <LandingMark size={34} mirrored hidden={flying} style={{ position: 'absolute', left: -9, top: -19 }} />
              </PressTarget>
              {flying && <Landing key={date} {...branchLanding(width)} size={34} mirrored onPhase={onPhase} />}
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
              dayPress.motion,
              { position: 'absolute', right: 22, top: 130, width: 106, height: 34, opacity: dim ? 0.55 : 1 },
            ]}
          >
            <Sheet radius={{ borderRadius: 13 }} color={sign} shadow="card" style={paper}>
              <View ref={takeoff} collapsable={false}>
                <Hand size={22} adjustsFontSizeToFit>
                  {leftToGo(left, total, !!g && g.count === 1 && g.streak.best <= 1)}
                </Hand>
              </View>
            </Sheet>
          </PressTarget>
          {party && !still && <Confetti />}
        </Animated.View>
      )}
    </>
  );
}
