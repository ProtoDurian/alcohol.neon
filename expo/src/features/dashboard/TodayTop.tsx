import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { type ComponentRef, useEffect, useState } from 'react';
import { Pressable, Text, useWindowDimensions, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { hand, usePaper } from '../../theme';
import { BadgeDot, GlassIconButton, Landing, PaperCard, ProgressRing, useNavigation, Wisp, WispBranch } from '../../ui';
import type { VisitGreeting } from '../visit/visitController';
import { visitNumber, visitNumberSize } from '../visit/visitStreak';
import { Confetti } from './Celebration';
import { type CircleMember, circleFriendLabel, circleOrder, ringValue } from './circleWeek';
import { leftToGo, type TodayPlan } from './todayPlan';

const hide = ['branch0', 'branch1', 'branch2', 'bug', 'wingNear', 'wingFar'];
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
      style={{ flexDirection: 'row', gap: 4, alignItems: 'center' }}
    >
      {shown.map(f => (
        <ProgressRing key={f.name} size={34} stroke={3} value={ringValue(f.percent)}>
          <Text style={{ color: p.ink, fontWeight: '600' }}>{f.name[0]?.toUpperCase() ?? '?'}</Text>
        </ProgressRing>
      ))}
      {more > 0 && <Text style={{ color: p.link }}>+{more}</Text>}
    </Pressable>
  );
}
type Props = {
  plan: TodayPlan;
  greeting: VisitGreeting | null;
  friends: CircleMember[] | null;
  dim: boolean;
  still: boolean;
  empty: boolean;
  party: boolean;
  visit: () => void;
  day: (section: string) => void;
  add: () => void;
  unread: number;
  measure: () => void;
  takeoff: (target: ComponentRef<typeof View> | null) => void;
};
export function TodayTop({
  plan,
  greeting: g,
  friends,
  dim,
  still,
  empty,
  party,
  visit,
  day,
  add,
  unread,
  measure,
  takeoff,
}: Props) {
  const { width } = useWindowDimensions(),
    p = usePaper(),
    nav = useNavigation();
  const [waited, setWaited] = useState(false);
  const [count, setCount] = useState(g?.from ?? 0);
  const date = g?.streak.today.getTime();
  const [flying, setFlying] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setWaited(true), 1500);
    return () => clearTimeout(timer);
  }, []);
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
    const timer = setTimeout(() => {
      setCount(g.count);
      setFlying(false);
      void impactAsync(ImpactFeedbackStyle.Light);
    }, 2500);
    return () => clearTimeout(timer);
  }, [g, still, date]);
  const left = plan.todo.length,
    total = plan.scheduled,
    win = total > 0 && left === 0;
  const wispLeft = -27 + (width - 390) / 2;
  const label =
    total === 0 ? 'Nothing due today' : win ? 'All done today' : `${left} habit${left === 1 ? '' : 's'} left today`;
  const sign = {
    backgroundColor: win ? p.pop : p.glass,
    borderRadius: 13,
    alignItems: 'center',
    justifyContent: 'center',
    elevation: 4,
  } as const;
  return (
    <>
      <View
        style={{ height: 44, marginTop: 6, paddingHorizontal: 20, flexDirection: 'row', alignItems: 'center', gap: 8 }}
      >
        <Text
          accessibilityRole="header"
          style={{ fontSize: 32, fontWeight: '700', color: p.ink, flex: 1 }}
          onLongPress={measure}
        >
          Today
        </Text>
        {empty ? (
          <GlassIconButton
            label="Add a habit"
            onTap={add}
            icon={<Text style={{ fontSize: 25, color: p.link }}>+</Text>}
          />
        ) : friends?.length ? (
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
      </View>
      {empty ? (
        g && (
          <Pressable onPress={visit} style={{ padding: 16 }}>
            <PaperCard padding={16}>
              <View style={{ height: 124, justifyContent: 'center' }}>
                <Text style={{ fontSize: 15, fontWeight: '600', color: p.link }}>{g.legend}</Text>
                <Text style={{ ...hand, fontSize: visitNumberSize(g.count, 'card'), color: p.ink }}>
                  {visitNumber(g.count)} {g.count === 1 ? 'day' : 'days'}
                </Text>
                <Text style={{ color: p.ink, maxWidth: '60%' }}>{g.subtitle(new Date().getHours())}</Text>
                <View style={{ position: 'absolute', right: 0, bottom: 0 }}>
                  <Wisp clip="daydream" width={122} still={still} />
                </View>
              </View>
            </PaperCard>
          </Pressable>
        )
      ) : (
        <View style={{ height: 176, opacity: g || waited ? 1 : 0 }}>
          <View pointerEvents="none" style={{ position: 'absolute', top: -6 }}>
            <WispBranch wispLeft={wispLeft} wispWidth={284} />
          </View>
          <View pointerEvents="none" style={{ position: 'absolute', top: -6, left: wispLeft }}>
            <Wisp width={284} still={still} clip={win ? 'hangNap' : 'swing'} hide={hide} />
          </View>
          <Svg width={124} height={112} style={{ position: 'absolute', right: 14, top: 27 }}>
            <Path
              stroke={p.dash}
              strokeWidth={2}
              d={g ? 'M22 0L20 36M102 0L104 36M34 90V112M90 90V112' : 'M34 0V112M90 0V112'}
            />
          </Svg>
          {g && (
            <>
              <Pressable
                onPress={visit}
                accessibilityLabel={`Visit streak, day ${visitNumber(g.count)}`}
                accessibilityHint="Opens your visit streak"
                style={[
                  sign,
                  {
                    position: 'absolute',
                    top: 60,
                    right: 14,
                    width: 124,
                    height: 58,
                    transform: [{ rotate: '1.5deg' }],
                  },
                ]}
              >
                <Text
                  numberOfLines={1}
                  adjustsFontSizeToFit
                  style={{ ...hand, fontSize: 34, color: p.ink, paddingHorizontal: 6 }}
                >
                  Day {visitNumber(count || g.from)}
                </Text>
              </Pressable>
              <Landing key={date} width={width} still={still || !flying} />
            </>
          )}
          <Pressable
            onPress={() => day('top')}
            disabled={dim}
            accessibilityLabel={label}
            accessibilityHint="Opens your day"
            style={[
              sign,
              {
                position: 'absolute',
                right: 22,
                top: 130,
                width: 106,
                height: 34,
                transform: [{ rotate: '-1.5deg' }],
                opacity: dim ? 0.55 : 1,
              },
            ]}
          >
            <View ref={takeoff} collapsable={false}>
              <Text
                numberOfLines={1}
                adjustsFontSizeToFit
                style={{ ...hand, fontSize: 22, color: p.ink, paddingHorizontal: 4 }}
              >
                {leftToGo(left, total, !!g && g.count === 1 && g.streak.best <= 1)}
              </Text>
            </View>
          </Pressable>
          {party && !still && <Confetti />}
        </View>
      )}
    </>
  );
}
