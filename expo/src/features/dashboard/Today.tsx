import { FlashList, type FlashListRef } from '@shopify/flash-list';
import { BlurTargetView } from 'expo-blur';
import {
  ImpactFeedbackStyle,
  impactAsync,
  NotificationFeedbackType,
  notificationAsync,
  selectionAsync,
} from 'expo-haptics';
import { useFocusEffect, useIsFocused, useRouter } from 'expo-router';
import { type ComponentRef, useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { AccessibilityInfo, AppState, Pressable, RefreshControl, Text, useWindowDimensions, View } from 'react-native';
import { Pressable as GesturePressable } from 'react-native-gesture-handler';
import Animated, {
  Easing,
  FadeIn,
  FadeOut,
  type SharedValue,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import type { HabitOverviewHabitRes as Habit } from '../../api/zinc';
import { files } from '../../config/storage';
import { LaunchTimeline } from '../../core/launchTimeline';
import type { Measurement } from '../../Measure';
import { measureOverview, measureSummary } from '../../measureFixture';
import { PushService } from '../../services/pushService';
import { useSession } from '../../session/hooks';
import { glassMotion, usePaper } from '../../theme';
import {
  AmbientBackdrop,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassBanner,
  GlassLoadingScreen,
  GlassTextButton,
  HabitArt,
  habitArt,
  Paper,
  PaperButton,
  useNavigation,
  useReducedMotion,
  useSheets,
  Wisp,
} from '../../ui';
import { useDebtBadge } from '../../ui/debtBadge';
import { useMotionEnabled } from '../../ui/motion';
import { GlassTarget, usePressScale, useTabTarget } from '../../ui/surfaces';
import { useNfcDeepLinkService } from '../nfc/nfcDeepLinks';
import { scanTag } from '../nfc/nfcService';
import { Icon } from '../profile/icons';
import { BillingNotices } from '../subscription/billingNotices';
import { PlanHint } from '../subscription/planHint';
import { tierLabel } from '../subscription/tier';
import { showUpgradeSheet } from '../subscription/upgradeSheet';
import { type VisitController, visitsOf } from '../visit/visitController';
import { Flight } from './Celebration';
import { DashboardController } from './dashboardController';
import { HabitRow } from './HabitRow';
import { SafetyNets } from './SafetyNets';
import { Summary } from './summary';
import { TodayTop, VisitCard } from './TodayTop';
import { justDone, sectionSteps, skipConfirmMessage, sortTimeOf, type TodayItem } from './todayPlan';

const playedWeeks = new Set<string>();
const easing = Easing.bezier(...glassMotion.curve);
const appearCurve = Easing.bezierFn(...glassMotion.curve);
function useSectionAppear(clock: SharedValue<number>, index: number, sliver: boolean, stale: boolean) {
  return useAnimatedStyle(() => {
    const t = (clock.value - 50 * Math.min(index, 6)) / glassMotion.slow;
    const opacity = appearCurve(Math.min(1, Math.max(0, t)));
    return {
      opacity: opacity * (stale ? 0.55 : 1),
      transform: [{ translateY: sliver ? 0 : 14 * (1 - opacity) }],
    };
  });
}
/** Runs from 0 each time a section comes in, as Flutter's Appear does. */
function useSectionClock(visible: boolean, still: boolean) {
  const clock = useSharedValue(0);
  useEffect(() => {
    const end = 300 + glassMotion.slow;
    if (!visible) clock.value = 0;
    else clock.value = still ? end : withTiming(end, { duration: end, easing: Easing.linear });
  }, [clock, visible, still]);
  return clock;
}
const emptyHide = ['wingFar', 'bug', 'wingNear'];
const PressTarget = Animated.createAnimatedComponent(GesturePressable);
const key = (i: TodayItem) => i.habit.id ?? i.habit.name ?? '';
type HabitRowData = { kind: 'habit'; item: TodayItem; group: TodayItem[]; index: number };
export type Row = HabitRowData | { kind: 'finished' };
function section(group: TodayItem[]): Row[] {
  return group.map((item, index) => ({ kind: 'habit', item, index, group }));
}
function undoMotion(entering: boolean, height: number) {
  'worklet';
  const config = { duration: glassMotion.fast, easing: Easing.linear };
  const offset = height * 0.3;
  return {
    initialValues: { opacity: entering ? 0 : 1, transform: [{ translateY: entering ? offset : 0 }] },
    animations: {
      opacity: withTiming(entering ? 1 : 0, config),
      transform: [{ translateY: withTiming(entering ? 0 : offset, config) }],
    },
  };
}
function UndoTimer({ still }: { still: boolean }) {
  const p = usePaper();
  const remaining = useSharedValue(1);
  useEffect(() => {
    remaining.value = still ? 1 : withTiming(0, { duration: 5000, easing: Easing.linear });
  }, [remaining, still]);
  const line = useAnimatedStyle(() => ({ transform: [{ scaleX: remaining.value }] }));
  return (
    <Animated.View
      style={[
        {
          position: 'absolute',
          bottom: 0,
          left: 0,
          right: 0,
          height: 3,
          backgroundColor: p.accent,
          transformOrigin: 'left',
        },
        line,
      ]}
    />
  );
}
function Empty({ add, follow, label }: { add: () => void; follow: boolean; label: string }) {
  const p = usePaper();
  const [waved, setWaved] = useState(false);
  return (
    <Glass radius={24} style={{ marginTop: 10 }}>
      <View style={{ paddingHorizontal: 14, paddingTop: 22, paddingBottom: 20, alignItems: 'center', gap: 10 }}>
        <View style={{ flexDirection: 'row', alignItems: 'flex-end', width: '100%', justifyContent: 'center' }}>
          <View style={{ flex: 1, alignItems: 'center' }}>
            <View style={{ height: 74, width: 156 }}>
              {['run', 'read', 'water'].map((name, i) => {
                const asset = habitArt(name);
                return asset == null ? null : (
                  <View
                    key={name}
                    style={{
                      position: 'absolute',
                      left: i * 47,
                      top: i === 1 ? 0 : 6,
                      borderWidth: 3,
                      borderRadius: 15,
                      borderColor: p.dark ? '#0a0a0a' : '#f2f2f7',
                      transform: [{ rotate: `${[-7, 6, 15][i]}deg` }],
                    }}
                  >
                    <HabitArt asset={asset} size={56} />
                  </View>
                );
              })}
            </View>
          </View>
          <View
            style={{
              width: 130,
              height: 120,
              justifyContent: 'flex-end',
              alignItems: 'flex-end',
              transform: [{ translateX: 8 }, { translateY: 4 }],
            }}
          >
            <Wisp
              width={138}
              hide={emptyHide}
              clip={waved ? 'daydream' : 'wave'}
              onLoop={() => setWaved(old => !old)}
            />
          </View>
        </View>
        <Text
          accessibilityRole="header"
          style={{ color: p.ink, fontSize: 18, lineHeight: 27, letterSpacing: -0.45, fontWeight: '700' }}
        >
          Make your first habit
        </Text>
        <Text
          style={{
            color: p.muted,
            fontSize: 15,
            lineHeight: 21.4,
            letterSpacing: -0.3,
            alignSelf: 'stretch',
            marginHorizontal: -2,
            textAlign: 'center',
            marginTop: -5,
          }}
        >
          {follow
            ? 'Choose what to do and on which days. Your timezone already follows your phone.'
            : 'Choose what to do and on which days.'}
        </Text>
        <Pressable
          onPress={add}
          accessibilityRole="button"
          accessibilityLabel={label}
          style={{ minHeight: 48, marginTop: 2, alignItems: 'center', flexDirection: 'row', gap: 6 }}
        >
          <Icon name="addRound" size={25} color={p.accent} />
          <Text style={{ fontSize: 15, letterSpacing: -0.2, fontWeight: '700', color: p.accent }}>Add a habit</Text>
        </Pressable>
      </View>
    </Glass>
  );
}
export function Today({ measurement }: { measurement?: Measurement }) {
  if (measurement) return <Dashboard measurement={measurement} />;
  return <LiveToday />;
}
function LiveToday() {
  const session = useSession();
  return <LiveDashboard key={session.generation} session={session} />;
}
function LiveDashboard({ session }: { session: ReturnType<typeof useSession> }) {
  const [visits] = useState(() => visitsOf(session));
  useSyncExternalStore(visits.subscribe, visits.snapshot);
  const links = useNfcDeepLinkService();
  return <Dashboard live={{ session, visits, links }} />;
}
function TodayDebt({ total }: { total?: string | null }) {
  useDebtBadge(total);
  return null;
}
type Live = {
  session: ReturnType<typeof useSession>;
  visits: VisitController;
  links: ReturnType<typeof useNfcDeepLinkService>;
};
function Dashboard(props: { live: Live; measurement?: never } | { measurement: Measurement; live?: never }) {
  const { live, measurement } = props;
  const session = live?.session,
    visits = live?.visits,
    links = live?.links;
  const [c] = useState(() => new DashboardController(session ?? null, measurement && measureOverview(false)));
  const [summary] = useState(() => new Summary(session ?? null, measurement && measureSummary));
  useSyncExternalStore(c.subscribe, c.snapshot);
  const nav = useNavigation(),
    sheets = useSheets(),
    router = useRouter(),
    p = usePaper();
  const { top, bottom } = useSafeAreaInsets(),
    focused = useIsFocused(),
    still = useReducedMotion();
  useSyncExternalStore(summary.subscribe, summary.snapshot);
  const [unread, setUnread] = useState(0),
    [refreshing, setRefreshing] = useState(false),
    [hint, setHint] = useState(!measurement),
    [expanded, setExpanded] = useState(false);
  const [revealed, setRevealed] = useState<{ id: string; side: number }>();
  const [dragging, setDragging] = useState(false);
  const [linger, setLinger] = useState<Record<string, 'stay' | 'leave'>>({});
  const [party, setParty] = useState(false),
    [flight, setFlight] = useState<{ x: number; y: number }>();
  const [pill, setPill] = useState(true);
  const [reader, setReader] = useState(false);
  const [scrolled, setScrolled] = useState(false);
  const [undoHeight, setUndoHeight] = useState(0);
  const [headerVisible, setHeaderVisible] = useState(true);
  const scrollState = useRef({ scrolled: false, headerVisible: true, pill: true });
  const headerHeight = useRef(0);
  const doneButton = useRef<ComponentRef<typeof View>>(null);
  const donePress = usePressScale(0.98);
  const active = useMotionEnabled();
  const { width, height } = useWindowDimensions();
  const [launch, setLaunch] = useState(false);
  const fly = useCallback(() => {
    const start = (x: number, y: number) => {
      setFlight({ x, y: Math.min(height - bottom - 20, Math.max(top + 20, y)) });
      const timer = setTimeout(() => {
        setFlight(undefined);
        timers.current.delete(timer);
      }, 1300);
      timers.current.add(timer);
    };
    if (target.current) target.current.measureInWindow((x, y, w, h) => start(x + w / 2, y + h / 2));
    else start(width / 2, top + 20);
  }, [top, bottom, width, height]);
  // Under a sheet the flight waits until Today is seen again.
  useEffect(() => {
    if (!launch || !active) return;
    setLaunch(false);
    fly();
  }, [launch, active, fly]);
  const arrow = useSharedValue(0);
  const arrowStyle = useAnimatedStyle(() => ({ transform: [{ rotate: `${arrow.value * 180}deg` }] }));
  useEffect(() => {
    arrow.value = withTiming(Number(expanded), { duration: still ? 0 : glassMotion.fast, easing: Easing.linear });
  }, [arrow, expanded, still]);
  useEffect(() => {
    void AccessibilityInfo.isScreenReaderEnabled().then(setReader);
    const subscription = AccessibilityInfo.addEventListener('screenReaderChanged', setReader);
    return () => subscription.remove();
  }, []);
  const shown = pill || reader;
  const opacity = useSharedValue(1);
  const pillStyle = useAnimatedStyle(() => ({
    opacity: opacity.value,
    transform: [{ translateY: (1 - opacity.value) * 10 }],
  }));
  const anchor = useRef(0),
    liveList = useRef<FlashListRef<Row>>(null),
    list = measurement?.list ?? liveList,
    target = useRef<ComponentRef<typeof View> | null>(null);
  const timers = useRef(new Set<ReturnType<typeof setTimeout>>());
  const previous = useRef(new Set<string>());
  const plan = c.plan,
    empty = !c.habits.length;
  const offer = c.undoOffer,
    offered = c.habits.find(h => h.id === offer?.id);
  const zone = session?.config?.timezone;
  const lastZone = useRef(zone);
  const ready = c.phase === 'ready';
  const appear = useSharedValue(0);
  const stale = c.stale;
  const measuring = !!measurement;
  const banners = Number(stale) + Number(!!c.actionError || !!c.refreshError);
  useEffect(() => {
    if (!ready) return;
    const end = 300 + glassMotion.slow;
    appear.value = still || measuring ? end : withTiming(end, { duration: end, easing: Easing.linear });
  }, [appear, ready, still, measuring]);
  // A check-in just accepted stays in its place from its first picture on, so its tick can draw in.
  const saving = session ? plan.items.filter(i => c.isBusy(i.habit)).map(key) : [];
  const [sent, setSent] = useState<string[]>([]);
  if (saving.join() !== sent.join()) {
    setSent(saving);
    const accepted = justDone(plan.items, sent, saving);
    if (accepted.length) setLinger(prev => ({ ...prev, ...Object.fromEntries(accepted.map(id => [id, 'stay'])) }));
  }
  const stays = (item: TodayItem) => !item.closed || linger[key(item)] || key(item) === measurement?.tickedId;
  const first = plan.items.filter(stays),
    later = plan.items.filter(i => !stays(i));
  // Once all is done, one card holds the heading and its rows. Before, they are two sections.
  const show = ready && later.length > 0,
    card = !first.length,
    quiet = still || measuring;
  const planHint = card && later.length > 0 && !plan.next && plan.scheduled > 0 && !!session?.userId && !!visits;
  const step = sectionSteps({
    banners,
    visit: !!visits?.greeting,
    empty,
    hint: first.some(i => i.open),
    first: !card,
    later: later.length > 0,
    expanded,
    plan: planHint,
  });
  const billingStyle = useSectionAppear(appear, step.billing, false, stale);
  const visitStyle = useSectionAppear(appear, step.visit, false, stale);
  const emptyStyle = useSectionAppear(appear, step.list, false, stale);
  const hintStyle = useSectionAppear(appear, step.hint, false, stale);
  const firstStyle = useSectionAppear(appear, step.list, true, stale);
  const planStyle = useSectionAppear(useSectionClock(ready && planHint, quiet), step.plan, false, stale);
  const netsStyle = useSectionAppear(appear, step.nets, false, stale);
  const titleStyle = useSectionAppear(useSectionClock(show && !card, quiet), step.list + 1, false, stale);
  const listStyle = useSectionAppear(useSectionClock(show && !card && expanded, quiet), step.list + 2, true, stale);
  const cardStyle = useSectionAppear(useSectionClock(show && card, quiet), step.list, true, stale);
  const doneStyle = card ? cardStyle : titleStyle,
    laterStyle = card ? cardStyle : listStyle;
  const backdrop = useTabTarget(ready);
  const loadExtras = useCallback(async () => {
    if (!session) return;
    const uid = session.userId;
    if (uid)
      void session.inbox.unreadCount(uid).then(r => {
        if (r.ok) setUnread(r.value);
      });
    await summary.load();
  }, [session, summary]);
  const reload = useCallback(async () => {
    if (!session) return;
    if (c.fromCache && !session.todayShown) return;
    const overview = c.load(true);
    if (session.todayShown) await Promise.all([overview, loadExtras()]);
    else await overview;
  }, [session, c, loadExtras]);
  useEffect(() => {
    if (!session) return;
    const push: PushService = PushService.instance;
    const open = () => {
      if (!push.takeOpenToday()) return;
      nav.selectTab('today');
      void reload();
    };
    const stop = push.subscribe(open);
    const stopArrivals = push.arrivals.subscribe(() => void c.load(true));
    open();
    return () => {
      stop();
      stopArrivals();
    };
  }, [nav, reload, c, session]);
  useEffect(() => {
    if (!links) return;
    const scan = async () => {
      if (!c.overview || !links.pendingScan) return;
      const version = links.consumeScan();
      const habit = c.plan.todo.find(i => i.habit.version.id === version)?.habit;
      if (!habit) {
        sheets.showGlassToast('That habit isn’t open today.');
        return;
      }
      void impactAsync(ImpactFeedbackStyle.Medium);
      const result = await scanTag();
      if (!result.ok) sheets.showErrorToast({ screen: 'today', problem: result.problem, thing: 'tag' });
      else if (result.value.kind === 'lazytax') nav.push('tap-complete', { tagId: result.value.tagId });
      else sheets.showGlassToast(`That isn’t a LazyTax tag. Scan the tag for ${habit.name ?? 'this habit'}.`);
    };
    const stop = links.subscribe(() => void scan());
    void scan();
    return stop;
  }, [c, c.overview, links, sheets, nav]);
  useFocusEffect(
    useCallback(() => {
      void reload();
    }, [reload]),
  );
  useEffect(() => {
    if (!session || !visits) return;
    const sub = AppState.addEventListener('change', state => {
      if (state === 'active' && session.todayShown) {
        void visits.open();
        void reload();
      }
    });
    const pending = timers.current;
    return () => {
      sub.remove();
      c.dispose();
      for (const t of pending) clearTimeout(t);
    };
  }, [c, visits, reload, session]);
  // At once, before the habits come: the branch waits for this answer.
  useEffect(() => {
    void visits?.open();
  }, [visits]);
  useEffect(() => {
    if (!session) return;
    if (lastZone.current && zone && lastZone.current !== zone) void c.load(true);
    lastZone.current = zone;
    const notice = session.takeTimezoneNotice();
    if (notice) sheets.showGlassToast(notice, 8000);
  }, [zone, c, session, sheets]);
  useEffect(() => {
    if (session?.todayShown && c.overview) void summary.circle();
  }, [c.overview, session?.todayShown, summary]);
  useEffect(() => {
    if (!session || !visits || (!ready && !c.error)) return;
    const generation = session.generation;
    // The first callback runs before paint. Start optional work on the next frame.
    let next = 0;
    const first = requestAnimationFrame(() => {
      next = requestAnimationFrame(() => {
        if (generation !== session.generation) return;
        if (ready) LaunchTimeline.todayShown(c.fromCache ? 'cache' : 'server');
        if (!session.todayShown) {
          session.markTodayShown();
          if (c.fromCache) void c.load(true);
          void loadExtras();
        }
        c.startDeviceSync();
      });
    });
    return () => {
      cancelAnimationFrame(first);
      cancelAnimationFrame(next);
    };
  }, [ready, c, c.error, session, loadExtras, visits]);
  useEffect(() => {
    if (!session?.todayShown) return;
    void files.read('row_hint').then(
      raw => {
        if (raw === 'seen') setHint(false);
      },
      () => {},
    );
  }, [session?.todayShown]);
  function dismissHint() {
    setHint(false);
    void files.write('row_hint', 'seen').catch(() => {});
  }
  useEffect(() => {
    if (!offer) return;
    const timer = setTimeout(() => c.clearUndoOffer(), 5000);
    return () => clearTimeout(timer);
  }, [offer, c]);
  useEffect(() => {
    opacity.value = still ? Number(shown) : withTiming(Number(shown), { duration: 180, easing });
  }, [shown, opacity, still]);
  useEffect(() => {
    if (!session) return;
    const toast = c.takeToast();
    if (toast) sheets.showErrorToast({ screen: 'today', problem: toast.problem, doing: toast.doing });
    const current = plan;
    const busy = new Set<string>();
    const after = (ms: number, task: () => void) => {
      const timer = setTimeout(() => {
        timers.current.delete(timer);
        task();
      }, ms);
      timers.current.add(timer);
    };
    for (const item of current.items) {
      const id = item.habit.id;
      if (!id) continue;
      if (c.isBusy(item.habit)) busy.add(id);
      if (!previous.current.has(id) || busy.has(id)) continue;
      if (item.state === 'skipped') {
        void impactAsync(ImpactFeedbackStyle.Light);
        after(120, () => impactAsync(ImpactFeedbackStyle.Light));
      }
      if (item.state !== 'done') continue;
      const week = !current.next && summary.finishesWeek(current);
      if (week && !playedWeeks.has(week)) {
        playedWeeks.add(week);
        if (still) void impactAsync(ImpactFeedbackStyle.Medium);
        else if (active) fly();
        else setLaunch(true);
      } else {
        void notificationAsync(NotificationFeedbackType.Success);
        if (!current.next) {
          after(220, () => impactAsync(ImpactFeedbackStyle.Heavy));
          if (!still) {
            setParty(true);
            after(1400, () => setParty(false));
          }
        }
      }
      after(900, () => setLinger(prev => ({ ...prev, [id]: 'leave' })));
      after(1160, () =>
        setLinger(prev => {
          const next = { ...prev };
          delete next[id];
          return next;
        }),
      );
    }
    previous.current = busy;
  }, [c, summary, sheets, still, plan, session, active, fly]);
  async function act(h: Habit, action: 'edit' | 'skip' | 'tick' | 'undo') {
    if (c.stale || c.isBusy(h)) return;
    if (action === 'edit') {
      if (h.id) await nav.open('edit-habit', { habitId: h.id, initialEnabled: h.enabled });
      return;
    }
    if (action === 'skip') {
      const limit = () => {
        const today = new Date(),
          next = new Date(today.getFullYear(), today.getMonth() + 1, 1);
        void showUpgradeSheet(
          nav,
          {
            limit: 'skips',
            title: 'No skips left this month',
            message: `You used all ${c.totalSkip}. They come back on 1 ${next.toLocaleDateString('en-US', { month: 'long' })}.`,
          },
          sheets,
        );
      };
      if (!c.skipsLeft) return limit();
      if (
        !(await sheets.showGlassConfirm({
          title: `Skip ${h.name ?? 'this habit'} today?`,
          message: skipConfirmMessage(c.skipsLeft, c.totalSkip),
          confirmLabel: 'Skip today',
        }))
      )
        return;
      await c.act(h, 'skip');
      if (c.actionError?.problem.code === 'tier_insufficient') {
        c.clearActionError();
        limit();
      }
      return;
    }
    if (action === 'undo') {
      if (
        await sheets.showGlassConfirm({
          title: `Mark “${h.name ?? 'this habit'}” as not done?`,
          message: 'You can do this until the day settles at 00:30.',
          confirmLabel: 'Mark as not done',
          cancelLabel: 'Keep it done',
        })
      )
        await c.act(h, 'undo');
      return;
    }
    if (h.proof === 'nfc') {
      const result = await nav.open<{ tagId: string | null }>('tag-check-in', { name: h.name ?? 'This habit' });
      if (!result) return;
      if (result.tagId) {
        nav.push('tap-complete', { tagId: result.tagId });
        return;
      }
    }
    void impactAsync(ImpactFeedbackStyle.Medium);
    await c.act(h, 'tick');
  }
  if (c.error)
    return (
      <AmbientBackdrop>
        {/* In the middle of what the status bar and the tab bar leave free. */}
        <View style={{ flex: 1, paddingTop: top, paddingBottom: bottom + 56 }}>
          <ErrorPage problem={c.error} screen="today" doing="open Today" onRetry={() => c.load()} />
        </View>
      </AmbientBackdrop>
    );
  if (!ready) return <GlassLoadingScreen />;
  const add = () => {
    void impactAsync(ImpactFeedbackStyle.Light);
    nav.push('new-habit');
  };
  const visit = () => {
    void selectionAsync();
    nav.push('visit', { visits });
  };
  const rows = section(first);
  if (later.length) rows.push({ kind: 'finished' });
  if (expanded) rows.push(...section(later));
  const label = later.every(i => i.state === 'done') ? 'Done today' : 'Finished today';
  const error = c.actionError;
  const max = summary.plan?.habitsMax,
    remaining = max == null ? null : max - c.habits.length;
  const tier = tierLabel(summary.plan?.key ?? '');
  const addLabel =
    remaining == null || !tier
      ? 'Add habit'
      : remaining > 0
        ? `Add habit. ${remaining} more on ${tier}`
        : `Add habit. You have used all ${max} on ${tier}`;
  const topBar = (
    <TodayTop
      plan={plan}
      greeting={visits?.greeting ?? measurement?.greeting ?? null}
      clip={measurement?.clip}
      friends={summary.friends}
      dim={c.stale}
      empty={empty}
      still={still}
      paused={!focused || !headerVisible || (measurement !== undefined && measurement.step < 0)}
      party={party}
      unread={unread}
      add={add}
      addLabel={addLabel}
      measure={() => router.push('/measure')}
      takeoff={view => {
        target.current = view;
      }}
      visit={visit}
      day={section => {
        void selectionAsync();
        nav.push('day', { section, controller: c, summary });
      }}
    />
  );
  const header = (
    <View
      onLayout={event => {
        headerHeight.current = event.nativeEvent.layout.height;
      }}
    >
      {!empty && topBar}
      <View style={{ marginHorizontal: 16 }}>
        {c.stale && <GlassBanner title="Updating Today…" body="Showing your last saved list until today's loads." />}
        {error ? (
          <View style={{ marginTop: 8 }}>
            <ErrorCard
              screen="today"
              problem={error.problem}
              doing={error.doing}
              name={error.name}
              onRetry={error.retry}
              onDismiss={() => c.clearActionError()}
            />
          </View>
        ) : (
          c.refreshError && (
            <View style={{ marginTop: 8 }}>
              <ErrorCard screen="today" problem={c.refreshError} doing="refresh Today" onRetry={() => c.load(true)} />
            </View>
          )
        )}
        {live && (
          <Animated.View style={billingStyle}>
            <BillingNotices />
          </Animated.View>
        )}
        {empty ? (
          <>
            {visits?.greeting && (
              <Animated.View style={[{ zIndex: 1 }, visitStyle]}>
                <VisitCard g={visits.greeting} visit={visit} still={still} />
              </Animated.View>
            )}
            <Animated.View style={emptyStyle}>
              <Empty add={add} label={addLabel} follow={!!session?.followPhoneTimezone} />
            </Animated.View>
          </>
        ) : (
          hint &&
          first.some(i => i.open) && (
            <Animated.View style={[{ flexDirection: 'row', alignItems: 'center', gap: 8 }, hintStyle]}>
              <Text style={{ color: p.muted, fontSize: 13, flex: 1 }}>
                Start on the name. Swipe right for Skip, left for Edit.
              </Text>
              <GlassTextButton label="Got it" onPressed={dismissHint} />
            </Animated.View>
          )
        )}
      </View>
    </View>
  );
  function render(row: Row) {
    if (row.kind === 'finished')
      return (
        <Animated.View style={doneStyle}>
          <PressTarget
            ref={doneButton}
            onPressIn={donePress.onPressIn}
            onPressOut={donePress.onPressOut}
            accessibilityRole="button"
            accessibilityLabel={`${label}, ${later.length}`}
            accessibilityState={{ expanded }}
            onPress={() => {
              void selectionAsync();
              setExpanded(!expanded);
              if (!expanded)
                requestAnimationFrame(() =>
                  doneButton.current?.measureInWindow((_, y) => {
                    if (list.current && y >= list.current.getWindowSize().height * 0.4)
                      list.current?.scrollToIndex({ index: rows.indexOf(row), viewPosition: 0.4, animated: !still });
                  }),
                );
            }}
            accessibilityHint={expanded ? 'Hides these habits' : 'Shows these habits'}
            style={[
              {
                marginHorizontal: 16,
                paddingHorizontal: first.length ? 6 : 14,
                marginTop: first.length ? 8 : 0,
                height: first.length ? 48 : 60,
                flexDirection: 'row',
                alignItems: 'center',
                justifyContent: 'space-between',
                backgroundColor: first.length ? undefined : p.glass,
                borderTopLeftRadius: 22,
                borderTopRightRadius: 22,
                borderBottomLeftRadius: expanded ? 0 : 22,
                borderBottomRightRadius: expanded ? 0 : 22,
              },
              donePress.motion,
            ]}
          >
            <Text style={{ color: p.ink, fontSize: 16, fontWeight: '600' }}>{label}</Text>
            <Animated.View style={arrowStyle}>
              <Icon name="downRound" />
            </Animated.View>
          </PressTarget>
        </Animated.View>
      );
    const { item, group, index } = row;
    const id = key(item);
    const tied = group.filter(i => sortTimeOf(i.habit) === sortTimeOf(item.habit));
    const move = (steps: number) => {
      const from = tied.indexOf(item),
        to = Math.min(tied.length - 1, Math.max(0, from + steps));
      if (to === from) return;
      const ids = tied.map(key);
      ids.splice(from, 1);
      ids.splice(to, 0, id);
      c.reorder(ids);
    };
    return (
      <Animated.View pointerEvents={c.stale ? 'none' : 'auto'} style={group === later ? laterStyle : firstStyle}>
        <HabitRow
          item={item}
          first={index === 0 && (first.length > 0 || group !== later)}
          last={index === group.length - 1}
          busy={c.isBusy(item.habit)}
          undo={c.canUndo(item.habit)}
          still={still}
          leaving={linger[id] === 'leave'}
          revealed={item.open && !c.isBusy(item.habit) && revealed?.id === id ? revealed.side : 0}
          reveal={side => {
            setRevealed(side ? { id, side } : undefined);
            if (side && hint) dismissHint();
          }}
          act={action => {
            setRevealed(undefined);
            void act(item.habit, action);
          }}
          move={c.canReorder && tied.length > 1 && !c.stale ? move : undefined}
          minStep={-tied.indexOf(item)}
          maxStep={tied.length - tied.indexOf(item) - 1}
          onDragChange={setDragging}
        />
      </Animated.View>
    );
  }
  return (
    <GlassTarget.Provider value={backdrop}>
      <View style={{ flex: 1 }}>
        {live && <TodayDebt total={c.overview?.totalDebt} />}
        <BlurTargetView ref={backdrop} style={{ flex: 1 }}>
          <Paper />
          <FlashList
            ref={list}
            scrollEnabled={!dragging}
            onLoad={measurement ? () => measurement.firstScreen(c, summary) : undefined}
            data={rows}
            getItemType={row => row.kind}
            keyExtractor={row => (row.kind === 'habit' ? key(row.item) : row.kind)}
            renderItem={({ item }) => render(item)}
            ListHeaderComponent={header}
            // The landing butterfly flies over the first habits.
            ListHeaderComponentStyle={{ zIndex: 1 }}
            ListFooterComponent={
              <>
                {planHint && session?.userId && visits && (
                  <Animated.View style={planStyle}>
                    <PlanHint user={session.userId} daysUsed={visits.daysUsed} />
                  </Animated.View>
                )}
                <Animated.View style={netsStyle}>
                  <SafetyNets c={c} summary={summary} />
                </Animated.View>
              </>
            }
            contentContainerStyle={{
              paddingTop: top + (empty ? 56 : 0),
              paddingBottom: bottom + 84 + (empty || c.stale ? 0 : 62) + (offer ? undoHeight + 12 : 0),
            }}
            refreshControl={
              live ? (
                <RefreshControl
                  refreshing={refreshing}
                  onRefresh={async () => {
                    setRefreshing(true);
                    try {
                      await reload();
                    } finally {
                      setRefreshing(false);
                    }
                  }}
                />
              ) : undefined
            }
            onScrollBeginDrag={() => setRevealed(undefined)}
            onScroll={e => {
              const { contentOffset, layoutMeasurement, contentSize } = e.nativeEvent;
              const y = contentOffset.y;
              const state = scrollState.current;
              const visible = y < headerHeight.current;
              if (visible !== state.headerVisible) {
                state.headerVisible = visible;
                setHeaderVisible(visible);
              }
              if (state.scrolled !== y > 0) {
                state.scrolled = y > 0;
                setScrolled(state.scrolled);
              }
              if (y <= 2 || y + layoutMeasurement.height >= contentSize.height - 2 || y < anchor.current - 12) {
                if (!state.pill) setPill(true);
                state.pill = true;
                anchor.current = y;
              } else if (y > anchor.current + 20) {
                if (state.pill) setPill(false);
                state.pill = false;
                anchor.current = y;
              }
            }}
          />
        </BlurTargetView>
        {(empty || scrolled) && (
          <Animated.View
            entering={still || empty ? undefined : FadeIn.duration(glassMotion.fast).easing(Easing.linear)}
            exiting={still || empty ? undefined : FadeOut.duration(glassMotion.fast).easing(Easing.linear)}
            style={{ position: 'absolute', top: 0, left: 0, right: 0 }}
          >
            <Glass blur strong radius={0}>
              <View style={{ height: top }} />
              {empty && topBar}
            </Glass>
          </Animated.View>
        )}
        <View
          pointerEvents="box-none"
          style={{ position: 'absolute', bottom: bottom + 68, left: 16, right: 16, alignItems: 'center', gap: 12 }}
        >
          {offer && offered && (
            <Animated.View
              key={offer.id}
              entering={still ? undefined : (values: { targetHeight: number }) => undoMotion(true, values.targetHeight)}
              exiting={
                still ? undefined : (values: { currentHeight: number }) => undoMotion(false, values.currentHeight)
              }
              onLayout={e => setUndoHeight(e.nativeEvent.layout.height)}
            >
              <Glass blur strong padding={12}>
                <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
                  <Text style={{ color: p.ink }}>
                    {offer.by === null
                      ? `${offered.name ?? 'Habit'} done`
                      : offer.by
                        ? `${offer.by} ticked ${offered.name ?? 'Habit'}`
                        : `${offered.name ?? 'Habit'} was already done`}
                  </Text>
                  {offer.by === null && <GlassTextButton label="Undo" onPressed={() => c.act(offered, 'undo')} />}
                </View>
                <UndoTimer still={still} />
              </Glass>
            </Animated.View>
          )}
          {!empty && !c.stale && (
            <Animated.View
              style={pillStyle}
              importantForAccessibility={shown ? 'auto' : 'no-hide-descendants'}
              accessibilityElementsHidden={!shown}
              pointerEvents={shown ? 'auto' : 'none'}
            >
              <PaperButton
                label="Add a habit"
                semanticLabel={addLabel}
                onPressed={add}
                expand={false}
                icon={<Text style={{ fontSize: 24, color: p.onAccent }}>+</Text>}
              />
            </Animated.View>
          )}
        </View>
        {flight && <Flight {...flight} />}
      </View>
    </GlassTarget.Provider>
  );
}
