// Opens one scene of the real app: its own screens, a made-up sign-in and made-up answers.
import { type ComponentType, type ReactNode, type RefObject, useEffect, useState } from 'react';
import { View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { createRoot } from 'react-dom/client';
import Inbox from '../../expo/app/inbox';
import NewHabit from '../../expo/app/new-habit';
import Timezone from '../../expo/app/timezone';
import CharityPicker from '../../expo/app/charity-picker';
import CharityFinder from '../../expo/app/charity-finder';
import KeepHabits from '../../expo/app/keep-habits';
import WebPlans from '../../expo/app/web-plans';
import DeleteWarning from '../../expo/app/delete-warning';
import BillingSuccess from '../../expo/app/billing-success';
import CheckingPurchase from '../../expo/app/checking-purchase';
import StatusCheck from '../../expo/app/status-check';
import OtherAccount from '../../expo/app/other-account';
import Restore from '../../expo/app/restore';
import TagCheckIn from '../../expo/app/tag-check-in';
import ActivityChooser from '../../expo/app/activity-chooser';
import FriendWatchers from '../../expo/app/friend-watchers';
import Stake from '../../expo/app/stake';
import Upgrade from '../../expo/app/upgrade';
import { pickFriendWatchers } from '../../expo/src/features/friends/friendWatcherSheet';
import Charity from '../../expo/app/charity';
import ChangePlan from '../../expo/app/change-plan';
import EditHabit from '../../expo/app/edit-habit';
import FlightDemo from '../../expo/app/flight-demo';
import Gate from '../../expo/app/gate';
import NewVacation from '../../expo/app/new-vacation';
import Owed from '../../expo/app/owed';
import PlanPicker from '../../expo/app/plan-picker';
import Settings from '../../expo/app/settings';
import Strava from '../../expo/app/strava';
import StravaConsent from '../../expo/app/strava-consent';
import TagInspector from '../../expo/app/tag-inspector';
import Subscription from '../../expo/app/subscription';
import TapComplete from '../../expo/app/tap-complete';
import Vacations from '../../expo/app/vacations';
import WispGallery from '../../expo/app/wisp-gallery';
import { Problem } from '../../expo/src/core/problem';
import { showBillingEnd } from '../../expo/src/features/subscription/billingPages';
import { showKeepHabitsNotice } from '../../expo/src/features/subscription/keepHabitsView';
import { AppConfig } from '../../expo/src/config/appConfig';
import { StakesFeature } from '../../expo/src/config/features';
import { setStorage } from '../../expo/src/config/storage';
import { rowHint } from '../../expo/src/features/dashboard/rowHint';
import { Day } from '../../expo/src/features/dashboard/Day';
import { Today } from '../../expo/src/features/dashboard/Today';
import { FriendsView } from '../../expo/src/features/friends/friendsView';
import { ProfileView } from '../../expo/src/features/profile/profileView';
import { SubscriptionController } from '../../expo/src/features/subscription/subscriptionController';
import { showUpgradeSheet } from '../../expo/src/features/subscription/upgradeSheet';
import { VisitSheet } from '../../expo/src/features/visit/VisitSheet';
import { SessionProvider, useSession } from '../../expo/src/session/hooks';
import { setTimezoneReader } from '../../expo/src/session/timezone';
import { usePaper } from '../../expo/src/theme';
import { type Navigation, SheetHandle, SheetHost, type Sheets, useNavigation, useSheets } from '../../expo/src/ui';
import { DebtBadge } from '../../expo/src/ui/debtBadge';
import { HomeBar } from '../../expo/src/ui/HomeBar';
import { Login } from '../../expo/src/ui/login';
import { SetTabTarget } from '../../expo/src/ui/surfaces';
import type { Scene } from './scenes';
import { RouteView, useRoutes } from './stubs/router';

const w = window as unknown as Record<string, unknown>;
const uid = 'user-1';
AppConfig.initialize('cloud.durian.pichu.alcohol.neon.app', null, false);
StakesFeature.answer(true);

// zinc, made up: the scene's answer for a path, or none at all where the scene waits.
let answers: Record<string, unknown> = {};
let waits: string[] = [];
let lost: string[] = [];
let holding = false;
setTimezoneReader(() =>
  holding && waits.includes('the timezone of the phone')
    ? (new Promise(() => {}) as never)
    : Intl.DateTimeFormat().resolvedOptions().timeZone,
);
w.answer = (url: string, init: RequestInit) => {
  const at = String(url);
  if (!at.startsWith(AppConfig.current.zincBaseUrl)) return undefined;
  const path = new URL(at).pathname.replace('/api/v1.0/', '');
  if (init?.method === 'POST' && path.endsWith('/executions')) Object.assign(answers, answers.then);
  const body = answers[path];
  if ((holding || body === undefined) && waits.includes(path)) return new Promise(() => {});
  if (lost.includes(path)) return Promise.reject(new TypeError('Network request failed'));
  return Promise.resolve(
    body == null
      ? new Response('{"title":"Not found","status":404}', { status: 404 })
      : new Response(JSON.stringify(body)),
  );
};

type LoginValue = NonNullable<React.ContextType<typeof Login>>;
const quiet = () => Promise.resolve(null);
function login(signedIn: boolean): LoginValue {
  const auth = {
    status: signedIn ? 'signedIn' : 'signedOut',
    subscribe: () => () => {},
    claims: () => ({ sub: uid, name: 'Alex' }),
    idToken: () => 'made-up',
    zincAccessToken: () => Promise.resolve('made-up'),
    takeLinkNotice: () => null,
    takeSignedOutNotice: () => null,
    nativeStore: new Proxy({}, { get: () => quiet }),
    restore: quiet,
    signIn: quiet,
    signOut: quiet,
  };
  return {
    state: signedIn ? { status: 'signedIn', name: 'Alex' } : { status: 'signedOut' },
    timings: [],
    ask: quiet,
    auth,
    cheering: false,
  } as unknown as LoginValue;
}
type Question = NonNullable<LoginValue['question']>;
const question = (kind: string, more: object = {}) =>
  ({ kind, answer() {}, cancel() {}, keepDraft() {}, ...more }) as unknown as Question;
const email = 'alex@example.com';
const signIn: Record<string, () => Partial<LoginValue>> = {
  email: () => ({ question: question('email') }),
  username: () => ({ question: question('username', { account: uid }) }),
  'bad-email': () => ({ question: question('email', { message: 'Check your email address.', draft: 'alex' }) }),
  'send-code': () => ({ question: question('code', { email, resendAt: Date.now() + 30000 }) }),
  'wrong-code': () => ({ question: question('code', { email, message: 'Wrong code.', resendAt: Date.now() + 27000 }) }),
  'right-code': () => ({ question: undefined, checking: question('code', { email, resendAt: Date.now() + 25000 }) }),
  'signed-in': () => ({ cheering: true, state: { status: 'busy' } as LoginValue['state'] }),
};
let setLogin: (change: Partial<LoginValue>) => void = () => {};

const sheets: Record<string, ComponentType> = {
  day: Day as ComponentType,
  visit: VisitSheet as ComponentType,
  'tag-check-in': TagCheckIn,
  'activity-chooser': ActivityChooser,
  'friend-watchers': FriendWatchers,
  stake: Stake,
  upgrade: Upgrade,
};
const pages: Record<string, ComponentType> = {
  'new-habit': NewHabit,
  timezone: Timezone,
  'charity-picker': CharityPicker,
  'charity-finder': CharityFinder,
  'keep-habits': KeepHabits,
  'web-plans': WebPlans,
  'delete-warning': DeleteWarning,
  'billing-success': BillingSuccess,
  'checking-purchase': CheckingPurchase,
  'status-check': StatusCheck,
  'other-account': OtherAccount,
  restore: Restore,
  inbox: Inbox,
  charity: Charity,
  'change-plan': ChangePlan,
  'edit-habit': EditHabit,
  'flight-demo': FlightDemo,
  'new-vacation': NewVacation,
  owed: Owed,
  'plan-picker': PlanPicker,
  settings: Settings,
  strava: Strava,
  'strava-consent': StravaConsent,
  'tag-inspector': TagInspector,
  subscription: Subscription,
  'tap-complete': TapComplete,
  vacations: Vacations,
  gallery: WispGallery,
  'billing-success': BillingSuccess,
  'checking-purchase': CheckingPurchase,
  'delete-warning': DeleteWarning,
  'keep-habits': KeepHabits,
  'other-account': OtherAccount,
  'status-check': StatusCheck,
};
// How a payment ended, by the name of its page.
const ends: Record<string, Parameters<typeof showBillingEnd>[2]> = {
  checking: 'checking',
  done: 'confirmed',
  waiting: 'pending',
  browser: 'webOpened',
  unsure: 'unsure',
  failed: 'failed',
  other: 'otherAccount',
};
const full = {
  limit: 'habits' as const,
  title: 'You have 5 habits',
  message: 'That is the most on Free.',
  note: 'Your new habit is saved. Come back to it any time.',
};
let tools: { nav: Navigation; sheets: Sheets; billing: () => Promise<SubscriptionController> } | undefined;
const tabs = ['today', 'friends', 'me'];

// Android's bottom sheet: a dimmed page, and the sheet at its content's height. It adds no room of its own.
function Sheet({ own, children }: { own: boolean; children: ReactNode }) {
  const p = usePaper();
  // expo/app/_layout.tsx gives the others their paper and their handle.
  const paper = { backgroundColor: p.glass, borderTopLeftRadius: 28, borderTopRightRadius: 28 };
  return (
    <View
      style={{
        position: 'absolute',
        inset: 0,
        justifyContent: 'flex-end',
        backgroundColor: '#0000008a',
      }}
    >
      <View style={own ? undefined : paper}>
        {!own && <SheetHandle />}
        {children}
      </View>
    </View>
  );
}
function Home({ tab }: { tab: string }) {
  const [owed, setOwed] = useState(false);
  const [target, setTarget] = useState<RefObject<View | null>>();
  return (
    <DebtBadge.Provider value={setOwed}>
      <SetTabTarget.Provider value={setTarget as never}>
        <View style={{ flex: 1 }}>
          {tab === 'today' ? <Today /> : tab === 'friends' ? <FriendsView tab /> : <ProfileView tab />}
        </View>
        <HomeBar target={target} index={tabs.indexOf(tab)} owed={owed} onTap={() => {}} />
      </SetTabTarget.Provider>
    </DebtBadge.Provider>
  );
}
function Open({ scene }: { scene: Scene }) {
  const nav = useNavigation();
  const sheets_ = useSheets();
  const session = useSession();
  const billing = async () => {
    const controller = new SubscriptionController({
      repository: session.subscriptions,
      storefront: { resolve: async () => ({ platform: 'android', countryCode: 'SG' }) } as never,
      userId: uid,
    });
    await controller.load();
    return controller;
  };
  tools = { nav, sheets: sheets_, billing };
  const routes = useRoutes();
  const p = usePaper();
  const ready = session.phase === 'ready';
  const [opened, setOpened] = useState(false);
  const home = tabs.includes(scene.page);
  // biome-ignore lint/correctness/useExhaustiveDependencies: a scene opens once
  useEffect(() => {
    if (!ready || home) return;
    const open = async () => {
      let params: Record<string, unknown> = {};
      let page = scene.page;
      if (page.startsWith('demo-')) params = { landing: page === 'demo-landing' };
      if (page.startsWith('demo-')) page = 'flight-demo';
      if (page === 'charity') params = { charityId: 'ch1' };
      if (page === 'edit-habit') params = { habitId: 'h1', initialEnabled: true };
      if (page === 'tap-complete') params = { tagId: 'abc123' };
      if (page.startsWith('pay-')) {
        const retry = async () => 'failed' as const;
        void showBillingEnd(nav, await billing(), ends[page.slice(4)], { tier: 'pro', retry });
        setOpened(true);
        return;
      }
      if (page === 'timezone')
        params = {
          timezones: ['Asia/Singapore', 'Asia/Tokyo', 'Europe/London'],
        };
      if (page === 'tag-check-in') params = { name: 'Read a chapter' };
      if (page === 'charity-picker') params = { causeRepository: session.causes };
      if (page === 'friend-watchers') {
        void pickFriendWatchers({
          initial: new Set(),
          load: () => session.friends.friends(uid),
        });
        setOpened(true);
        return;
      }
      if (
        [
          'plan-picker',
          'change-plan',
          'web-plans',
          'keep-habits',
          'delete-warning',
          'billing-success',
          'checking-purchase',
          'status-check',
          'other-account',
          'restore',
          'upgrade',
        ].includes(page)
      ) {
        const controller = await billing();
        const [, pro, ultimate] = controller.plans;
        params =
          scene.tier === 'pro' ? { controller, from: pro, to: ultimate } : { controller, from: ultimate, to: pro };
        if (page === 'billing-success') params = { controller, tier: scene.tier };
        if (page === 'status-check')
          params = {
            controller,
            wisp: 'nap',
            title: 'Payment pending',
            body: 'Follow the steps in Google Play to finish. You keep Free until then.',
            secondLabel: 'Done',
          };
        if (page === 'upgrade')
          params = {
            controller,
            limit: 'habits',
            title: 'You have 5 habits',
            message: 'That is the most on Free.',
          };
      }
      nav.push(page as never, params);
      setOpened(true);
    };
    void open();
  }, [ready]);
  useEffect(() => {
    if (ready) holding = true;
  }, [ready]);
  if (!ready) return scene.page === 'launch' ? <Gate /> : null;
  const layers: {
    name: string;
    route: (typeof routes)[number] | null;
    view: ReactNode;
  }[] = [];
  if (home || sheets[scene.page]) {
    const tab = home ? scene.page : 'today';
    layers.push({ name: tab, route: null, view: <Home tab={tab} /> });
  }
  for (const route of routes) {
    const Screen = sheets[route.name] ?? pages[route.name];
    if (!Screen) continue;
    const screen = <Screen />;
    layers.push({
      name: route.name,
      route,
      view: sheets[route.name] ? <Sheet own={route.name === 'day' || route.name === 'visit'}>{screen}</Sheet> : screen,
    });
  }
  if (!home && !opened) return null;
  return layers.map((layer, i) => (
    <View
      key={layer.route?.key ?? 'home'}
      style={{ position: 'absolute', inset: 0, backgroundColor: sheets[layer.name] ? undefined : p.background }}
    >
      <RouteView route={layer.route} focused={i === layers.length - 1}>
        {layer.view}
      </RouteView>
    </View>
  ));
}
function App({ scene }: { scene: Scene }) {
  const signed = !['sign-in', 'email', 'username'].includes(scene.page);
  const [value, setValue] = useState<LoginValue>(() => ({ ...login(signed), ...signIn[scene.page]?.() }));
  setLogin = change => setValue(old => ({ ...old, ...change }));
  return (
    <Login.Provider value={value}>
      <SessionProvider login={value}>
        <SheetHost>{signed ? <Open scene={scene} /> : <Gate />}</SheetHost>
      </SessionProvider>
    </Login.Provider>
  );
}

const date = (back: number) => {
  const d = new Date(Date.now() - back * 86400000);
  return `${String(d.getDate()).padStart(2, '0')}-${String(d.getMonth() + 1).padStart(2, '0')}-${d.getFullYear()}`;
};
w.open_ = (scene: Scene) => {
  answers = { ...scene.data };
  waits = scene.waits;
  lost = scene.lost;
  holding = scene.page === 'launch';
  const back = scene.visits === 'today' ? 0 : 1;
  const visits = {
    userId: uid,
    lastOpen: date(back),
    best: 52,
    dates: Array.from({ length: 40 - back }, (_, i) => date(i + back)),
    queue: [],
    vacations: [],
  };
  const files = new Map<string, string | null>([
    ['row_hint', 'seen'],
    // Today must not open its own sheet a moment before the scene does.
    [`billing_notices_${uid}`, JSON.stringify({ keep: 'free@2027-01-22T00:00:00.000Z' })],
    ['visits', scene.visits === 'none' ? null : JSON.stringify(visits)],
  ]);
  setStorage({
    read: key => Promise.resolve(files.get(key) ?? null),
    write: (key, text) => {
      files.set(key, text);
      return Promise.resolve();
    },
  });
  void rowHint.load();
  const initialMetrics = {
    frame: { x: 0, y: 0, width: 412, height: 915 },
    insets: { top: 40, bottom: 24, left: 0, right: 0 },
  };
  createRoot(document.getElementById('root') as HTMLElement).render(
    <SafeAreaProvider initialMetrics={initialMetrics}>
      <GestureHandlerRootView style={{ flex: 1 }}>
        <App scene={scene} />
      </GestureHandlerRootView>
    </SafeAreaProvider>,
  );
};
// What a scene's step does here; a place to tap is found by its words.
const words: Record<string, string> = {
  'open-day': 'habits left today',
  'open-visit': 'Visit streak, day',
  tick: 'Check in Read',
};
w.act_ = (act: string, to?: string) => {
  if (act === 'keyboard') (w.keyboard_ as (height: number) => void)(300);
  else if (act === 'blur') (document.activeElement as HTMLElement | null)?.blur();
  else if (signIn[act]) setLogin(signIn[act]());
  else if (act === 'close') tools?.nav.pop();
  else if (act === 'open-error')
    void tools?.sheets.showErrorSheet({
      problem: Problem.local('Service unavailable', { status: 503 }),
      screen: 'profile',
      doing: 'delete your account',
      thing: 'account',
      onRetry: () => {},
    });
  else if (act === 'open-upgrade') void (tools && showUpgradeSheet(tools.nav, full, tools.sheets));
  else if (act === 'keep-notice')
    void tools?.billing().then(c => tools && showKeepHabitsNotice(tools.nav, tools.sheets, c));
  else {
    const text = to ?? words[act];
    const all = [...document.querySelectorAll<HTMLElement>('[aria-label],[role=button],div,span')];
    const found =
      all.find(e => e.getAttribute('aria-label')?.includes(text) && e.getBoundingClientRect().width) ??
      all.find(e => !e.children.length && e.textContent?.trim() === text);
    if (!found)
      throw new Error(
        `Nothing to tap says ${text}: ${all.flatMap(e => e.getAttribute('aria-label') ?? []).join(' | ')}`,
      );
    if (text === 'Complete with Strava') found.scrollIntoView({ block: 'start' });
    const r = found.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  }
};

// The box of every sloth and butterfly, and what the sloth plays.
type Fiber = {
  type?: { name?: string } | string;
  memoizedProps?: Record<string, unknown>;
  return?: Fiber;
  alternate?: Fiber;
};
const fiberOf = (e: Element) =>
  (e as unknown as Record<string, Fiber>)[Object.keys(e).find(k => k.startsWith('__reactFiber$')) ?? ''];
const nameOf = (f: Fiber) => (typeof f.type === 'function' ? (f.type as { name: string }).name : '');
w.boxes_ = () => {
  const notes = [...((w.puppets as Map<object, Record<string, unknown>>)?.values() ?? [])];
  const list = [];
  const opacity = (e: Element | null) => {
    let all = 1;
    for (let at = e; at; at = at.parentElement) all *= Number(getComputedStyle(at).opacity);
    return Math.round(all * 100) / 100;
  };
  for (const e of document.querySelectorAll('canvas')) {
    let f: Fiber | undefined = fiberOf(e);
    while (f && !['Drawing', 'Puppet'].includes(nameOf(f)) && nameOf(f) !== 'Branch') f = f.return;
    const r = e.getBoundingClientRect();
    const p = f?.memoizedProps;
    if (!r.width) continue;
    const box = { x: r.x, y: r.y, w: r.width, h: r.height, opacity: opacity(e) };
    if (p?.pose) {
      // React keeps two copies of a component and the canvas may point at the older one.
      const clips = [p.clip, f?.alternate?.memoizedProps?.clip];
      const now = notes
        .filter(n => clips.includes(n.clip) && n.pose === p.pose)
        .sort((a, b) => Number(b.at) - Number(a.at))[0];
      list.push({
        kind: 'wisp',
        pose: p.pose,
        clip: now?.clip ?? p.clip,
        ...box,
        time: now?.time,
        controls: now?.controls,
      });
    } else if (f) list.push({ kind: 'branch', ...box });
  }
  // The browser shows the picture of the box around an img, and hides the img itself.
  for (const e of document.querySelectorAll('img')) {
    const r = e.getBoundingClientRect();
    const src = decodeURIComponent(e.src);
    const name = src.match(
      /(wisp\/(?:face\/)?\w+|wisp[\w]*|visit_\w+|butterfly\w*|hold\w*|gaegu\d|wing\w*)(?:@\w+)?(?:\.\w+)?\.webp|gaegu\d\.png/,
    )?.[0];
    if (name && r.width)
      list.push({
        kind: name.replace(/\..*/, ''),
        x: r.x,
        y: r.y,
        w: r.width,
        h: r.height,
        opacity: opacity(e.parentElement),
      });
  }
  return list;
};
w.ready = true;
