// Opens one scene of the real app: its own screens, a made-up sign-in and made-up answers.
import { type ComponentType, type ReactNode, type RefObject, useEffect, useState } from 'react';
import { View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider, useSafeAreaInsets } from 'react-native-safe-area-context';
import { createRoot } from 'react-dom/client';
import Inbox from '../../expo/app/inbox';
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
import Subscription from '../../expo/app/subscription';
import TapComplete from '../../expo/app/tap-complete';
import Vacations from '../../expo/app/vacations';
import WispGallery from '../../expo/app/wisp-gallery';
import { AppConfig } from '../../expo/src/config/appConfig';
import { StakesFeature } from '../../expo/src/config/features';
import { setStorage } from '../../expo/src/config/storage';
import { Day } from '../../expo/src/features/dashboard/Day';
import { Today } from '../../expo/src/features/dashboard/Today';
import { FriendsView } from '../../expo/src/features/friends/friendsView';
import { ProfileView } from '../../expo/src/features/profile/profileView';
import { SubscriptionController } from '../../expo/src/features/subscription/subscriptionController';
import { VisitSheet } from '../../expo/src/features/visit/VisitSheet';
import { SessionProvider, useSession } from '../../expo/src/session/hooks';
import { usePaper } from '../../expo/src/theme';
import { SheetHost, useNavigation } from '../../expo/src/ui';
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
let holding = false;
w.answer = (url: string, init: RequestInit) => {
  const at = String(url);
  if (!at.startsWith(AppConfig.current.zincBaseUrl)) return undefined;
  const path = new URL(at).pathname.replace('/api/v1.0/', '');
  if (init?.method === 'POST' && path.endsWith('/executions')) Object.assign(answers, answers.then);
  const body = answers[path];
  if (holding && waits.includes(path)) return new Promise(() => {});
  return Promise.resolve(
    body === undefined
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

const sheets: Record<string, ComponentType> = { day: Day as ComponentType, visit: VisitSheet as ComponentType };
const pages: Record<string, ComponentType> = {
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
  subscription: Subscription,
  'tap-complete': TapComplete,
  vacations: Vacations,
  gallery: WispGallery,
};
const tabs = ['today', 'friends', 'me'];

// Android's bottom sheet: a dimmed page, and the sheet at its own height or its detent.
function Sheet({ name, children }: { name: string; children: ReactNode }) {
  const { bottom } = useSafeAreaInsets();
  return (
    <View style={{ position: 'absolute', inset: 0, justifyContent: 'flex-end', backgroundColor: '#0000008a' }}>
      <View
        style={{
          height: name === 'day' ? '85%' : undefined,
          paddingBottom: name === 'day' ? 0 : bottom,
          borderTopLeftRadius: 28,
          borderTopRightRadius: 28,
          overflow: name === 'day' ? 'hidden' : undefined,
        }}
      >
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
  const session = useSession();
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
      if (page === 'plan-picker' || page === 'change-plan') {
        const controller = new SubscriptionController({
          repository: session.subscriptions,
          storefront: { resolve: async () => ({ platform: 'android', countryCode: 'SG' }) } as never,
          userId: uid,
        });
        await controller.load();
        const [, pro, ultimate] = controller.plans;
        params =
          scene.tier === 'pro' ? { controller, from: pro, to: ultimate } : { controller, from: ultimate, to: pro };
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
  const layers: { name: string; route: (typeof routes)[number] | null; view: ReactNode }[] = [];
  if (home) layers.push({ name: scene.page, route: null, view: <Home tab={scene.page} /> });
  for (const route of routes) {
    const Screen = sheets[route.name] ?? pages[route.name];
    if (!Screen) continue;
    const screen = <Screen />;
    layers.push({
      name: route.name,
      route,
      view: sheets[route.name] ? <Sheet name={route.name}>{screen}</Sheet> : screen,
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
    ['visits', scene.visits === 'none' ? null : JSON.stringify(visits)],
  ]);
  setStorage({
    read: key => Promise.resolve(files.get(key) ?? null),
    write: (key, text) => {
      files.set(key, text);
      return Promise.resolve();
    },
  });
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
  else {
    const text = to ?? words[act];
    const all = [...document.querySelectorAll<HTMLElement>('[aria-label],[role=button],div')];
    const found =
      all.find(e => e.getAttribute('aria-label')?.includes(text) && e.getBoundingClientRect().width) ??
      all.find(e => !e.children.length && e.textContent?.trim() === text);
    if (!found)
      throw new Error(
        `Nothing to tap says ${text}: ${all.flatMap(e => e.getAttribute('aria-label') ?? []).join(' | ')}`,
      );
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
    while (f && nameOf(f) !== 'Puppet' && nameOf(f) !== 'Branch') f = f.return;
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
      /(wisp[\w]*|visit_\w+|butterfly\w*|hold\w*|gaegu\d|wing\w*)(?:@\w+)?(?:\.\w+)?\.webp|gaegu\d\.png/,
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
