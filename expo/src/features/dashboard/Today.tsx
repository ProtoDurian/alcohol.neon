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
import { AccessibilityInfo, AppState, Pressable, RefreshControl, Text, View } from 'react-native';
import Animated, { useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import type { HabitOverviewHabitRes as Habit } from '../../api/zinc';
import { files } from '../../config/storage';
import { LaunchTimeline } from '../../core/launchTimeline';
import { PushService } from '../../services/pushService';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import {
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
import { GlassTarget, useTabTarget } from '../../ui/surfaces';
import { useNfcDeepLinkService } from '../nfc/nfcDeepLinks';
import { scanTag } from '../nfc/nfcService';
import { BillingNotices } from '../subscription/billingNotices';
import { PlanHint } from '../subscription/planHint';
import { tierLabel } from '../subscription/tier';
import { showUpgradeSheet } from '../subscription/upgradeSheet';
import { VisitController } from '../visit/visitController';
import { Flight } from './Celebration';
import { DashboardController } from './dashboardController';
import { HabitRow } from './HabitRow';
import { SafetyNets } from './SafetyNets';
import { Summary } from './summary';
import { TodayTop, VisitCard } from './TodayTop';
import { skipConfirmMessage, sortTimeOf, type TodayItem } from './todayPlan';

const playedWeeks = new Set<string>();
const key = (i: TodayItem) => i.habit.id ?? i.habit.name ?? '';
type HabitRowData = { kind: 'habit'; item: TodayItem; group: TodayItem[]; index: number };
type Row = HabitRowData | { kind: 'finished' };
function section(group: TodayItem[]): Row[] {
  return group.map((item, index) => ({ kind: 'habit', item, index, group }));
}
function Empty({ add, follow, label }: { add: () => void; follow: boolean; label: string }) {
  const p = usePaper();
  const [waved, setWaved] = useState(false);
  return (
    <Glass radius={24} style={{ marginTop: 10 }}>
      <View style={{ paddingHorizontal: 14, paddingTop: 22, paddingBottom: 20, alignItems: 'center', gap: 10 }}>
        <View style={{ flexDirection: 'row', alignItems: 'flex-end', width: '100%', justifyContent: 'center' }}>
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
          <View
            style={{
              width: 130,
              height: 120,
              justifyContent: 'flex-end',
              transform: [{ translateX: 8 }, { translateY: 4 }],
            }}
          >
            <Wisp width={138} clip={waved ? 'daydream' : 'wave'} onLoop={() => setWaved(true)} />
          </View>
        </View>
        <Text
          accessibilityRole="header"
          style={{ color: p.ink, fontSize: 18, letterSpacing: -0.45, fontWeight: '700' }}
        >
          Make your first habit
        </Text>
        <Text style={{ color: p.muted, fontSize: 15, textAlign: 'center', marginTop: -5 }}>
          Choose what to do and on which days.{follow ? ' Your timezone already follows your phone.' : ''}
        </Text>
        <Pressable
          onPress={add}
          accessibilityRole="button"
          accessibilityLabel={label}
          style={{ minHeight: 48, alignItems: 'center', flexDirection: 'row', gap: 6 }}
        >
          <Text style={{ fontSize: 26, color: p.accent }}>+</Text>
          <Text style={{ fontSize: 15, fontWeight: '700', color: p.accent }}>Add a habit</Text>
        </Pressable>
      </View>
    </Glass>
  );
}
export function Today() {
  const session = useSession();
  return <Dashboard key={session.generation} />;
}
function Dashboard() {
  const session = useSession(),
    nav = useNavigation(),
    sheets = useSheets(),
    router = useRouter(),
    p = usePaper();
  const links = useNfcDeepLinkService(),
    { top, bottom } = useSafeAreaInsets(),
    focused = useIsFocused(),
    still = useReducedMotion();
  const [c] = useState(() => new DashboardController(session));
  const [summary] = useState(() => new Summary(session));
  const [visits] = useState(() => new VisitController(session));
  useSyncExternalStore(c.subscribe, c.snapshot);
  useDebtBadge(c.overview?.totalDebt);
  useSyncExternalStore(summary.subscribe, summary.snapshot);
  useSyncExternalStore(visits.subscribe, visits.snapshot);
  const [unread, setUnread] = useState(0),
    [refreshing, setRefreshing] = useState(false),
    [hint, setHint] = useState(true),
    [expanded, setExpanded] = useState(false);
  const [revealed, setRevealed] = useState<{ id: string; side: number }>();
  const [linger, setLinger] = useState<Record<string, 'stay' | 'leave'>>({});
  const [party, setParty] = useState(false),
    [flight, setFlight] = useState<{ x: number; y: number }>();
  const [pill, setPill] = useState(true);
  const [reader, setReader] = useState(false);
  const [scrolled, setScrolled] = useState(false);
  const [undoHeight, setUndoHeight] = useState(0);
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
    list = useRef<FlashListRef<Row>>(null),
    target = useRef<ComponentRef<typeof View> | null>(null);
  const timers = useRef(new Set<ReturnType<typeof setTimeout>>());
  const previous = useRef(new Set<string>());
  const plan = c.plan,
    empty = !c.habits.length;
  const offer = c.undoOffer,
    offered = c.habits.find(h => h.id === offer?.id);
  const zone = session.config?.timezone;
  const lastZone = useRef(zone);
  const ready = c.phase === 'ready';
  const backdrop = useTabTarget(ready);
  const loadExtras = useCallback(async () => {
    const uid = session.userId;
    if (uid)
      void session.inbox.unreadCount(uid).then(r => {
        if (r.ok) setUnread(r.value);
      });
    await summary.load();
  }, [session, summary]);
  const reload = useCallback(async () => {
    if (c.fromCache && !session.todayShown) return;
    const overview = c.load(true);
    if (session.todayShown) await Promise.all([overview, loadExtras()]);
    else await overview;
  }, [session, c, loadExtras]);
  useEffect(() => {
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
  }, [nav, reload, c]);
  useEffect(() => {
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
  useEffect(() => {
    if (lastZone.current && zone && lastZone.current !== zone) void c.load(true);
    lastZone.current = zone;
    const notice = session.takeTimezoneNotice();
    if (notice) sheets.showGlassToast(notice, 8000);
  }, [zone, c, session, sheets]);
  useEffect(() => {
    if (session.todayShown && c.overview) void summary.circle();
  }, [c.overview, session.todayShown, summary]);
  useEffect(() => {
    if (!ready && !c.error) return;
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
          void visits.open();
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
    if (!session.todayShown) return;
    void files.read('row_hint').then(
      raw => {
        if (raw === 'seen') setHint(false);
      },
      () => {},
    );
  }, [session.todayShown]);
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
    opacity.value = still ? Number(shown) : withTiming(Number(shown), { duration: 180 });
  }, [shown, opacity, still]);
  useEffect(() => {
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
      if (week && !playedWeeks.has(week) && !still && target.current) {
        playedWeeks.add(week);
        target.current.measureInWindow((x, y, w, h) => {
          setFlight({ x: x + w / 2, y: y + h / 2 });
          after(1300, () => setFlight(undefined));
        });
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
      if (!still) {
        setLinger(prev => ({ ...prev, [id]: 'stay' }));
        after(900, () => setLinger(prev => ({ ...prev, [id]: 'leave' })));
        after(1160, () =>
          setLinger(prev => {
            const next = { ...prev };
            delete next[id];
            return next;
          }),
        );
      }
    }
    previous.current = busy;
  }, [c, summary, sheets, still, plan]);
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
  if (c.error) return <ErrorPage problem={c.error} screen="today" doing="open Today" onRetry={() => c.load()} />;
  if (!ready) return <GlassLoadingScreen launch />;
  const add = () => {
    void impactAsync(ImpactFeedbackStyle.Light);
    nav.push('new-habit');
  };
  const visit = () => {
    void selectionAsync();
    nav.push('visit', { visits });
  };
  const first = plan.items.filter(i => !i.closed || linger[key(i)]),
    later = plan.items.filter(i => i.closed && !linger[key(i)]);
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
      greeting={visits.greeting}
      friends={summary.friends}
      dim={c.stale}
      empty={empty}
      still={still || !focused}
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
    <>
      {!empty && topBar}
      <View style={{ marginHorizontal: 16, gap: 8 }}>
        {c.stale && <GlassBanner title="Updating Today…" body="Showing your last saved list until today's loads." />}
        {error ? (
          <ErrorCard
            screen="today"
            problem={error.problem}
            doing={error.doing}
            name={error.name}
            onRetry={error.retry}
            onDismiss={() => c.clearActionError()}
          />
        ) : (
          c.refreshError && (
            <ErrorCard screen="today" problem={c.refreshError} doing="refresh Today" onRetry={() => c.load(true)} />
          )
        )}
        <BillingNotices />
        {empty ? (
          <>
            {visits.greeting && <VisitCard g={visits.greeting} visit={visit} still={still || !focused} />}
            <Empty add={add} label={addLabel} follow={session.followPhoneTimezone} />
          </>
        ) : (
          hint &&
          first.some(i => i.open) && (
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
              <Text style={{ color: p.muted, fontSize: 13, flex: 1 }}>
                Start on the name. Swipe right for Skip, left for Edit.
              </Text>
              <GlassTextButton label="Got it" onPressed={dismissHint} />
            </View>
          )
        )}
      </View>
    </>
  );
  function render(row: Row) {
    if (row.kind === 'finished')
      return (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={`${label}, ${later.length}`}
          accessibilityState={{ expanded }}
          onPress={() => {
            void selectionAsync();
            setExpanded(!expanded);
            if (!expanded)
              requestAnimationFrame(() =>
                list.current?.scrollToIndex({ index: rows.indexOf(row), viewPosition: 0.4, animated: !still }),
              );
          }}
          accessibilityHint={expanded ? 'Hides these habits' : 'Shows these habits'}
          style={{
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
          }}
        >
          <Text style={{ color: p.ink, fontSize: 16, fontWeight: '600' }}>{label}</Text>
          <Text style={{ color: p.ink, fontSize: 20 }}>{expanded ? '⌃' : '⌄'}</Text>
        </Pressable>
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
      void impactAsync(ImpactFeedbackStyle.Light);
    };
    return (
      <View pointerEvents={c.stale ? 'none' : 'auto'} style={{ opacity: c.stale ? 0.55 : 1 }}>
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
        />
      </View>
    );
  }
  return (
    <GlassTarget.Provider value={backdrop}>
      <View style={{ flex: 1 }}>
        <BlurTargetView ref={backdrop} style={{ flex: 1 }}>
          <Paper />
          <FlashList
            ref={list}
            data={rows}
            getItemType={row => row.kind}
            keyExtractor={row => (row.kind === 'habit' ? key(row.item) : row.kind)}
            renderItem={({ item }) => render(item)}
            ListHeaderComponent={header}
            ListFooterComponent={
              <>
                {!plan.next && plan.scheduled > 0 && session.userId && (
                  <PlanHint user={session.userId} daysUsed={visits.daysUsed} />
                )}
                <SafetyNets c={c} summary={summary} />
              </>
            }
            contentContainerStyle={{
              paddingTop: top + (empty ? 56 : 0),
              paddingBottom: bottom + 84 + (empty || c.stale ? 0 : 62) + (offer ? undoHeight + 12 : 0),
            }}
            refreshControl={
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
            }
            onScrollBeginDrag={() => setRevealed(undefined)}
            onScroll={e => {
              const { contentOffset, layoutMeasurement, contentSize } = e.nativeEvent;
              const y = contentOffset.y;
              setScrolled(y > 0);
              if (y <= 2 || y + layoutMeasurement.height >= contentSize.height - 2 || y < anchor.current - 12) {
                setPill(true);
                anchor.current = y;
              } else if (y > anchor.current + 20) {
                setPill(false);
                anchor.current = y;
              }
            }}
          />
        </BlurTargetView>
        {(empty || scrolled) && (
          <Glass blur strong radius={0} style={{ position: 'absolute', top: 0, left: 0, right: 0 }}>
            <View style={{ height: top }} />
            {empty && topBar}
          </Glass>
        )}
        <View
          pointerEvents="box-none"
          style={{ position: 'absolute', bottom: bottom + 68, left: 16, right: 16, alignItems: 'center', gap: 12 }}
        >
          {offer && offered && (
            <View onLayout={e => setUndoHeight(e.nativeEvent.layout.height)}>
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
              </Glass>
            </View>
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
