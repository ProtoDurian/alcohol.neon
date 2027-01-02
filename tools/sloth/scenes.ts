// Every sloth scene: the page, its made-up data, what happens and when to look.
// Both renderers play this one list. `bun scenes.ts` writes it as out/scenes.json.
import { join } from 'node:path';

type Json = unknown;
export type Act = { at: number; act: string; to?: string };
export type Scene = {
  name: string;
  page: string;
  times: number[];
  do: Act[];
  data: Record<string, Json>;
  /** The phone's own visits: none yet, yesterday's, or today's already counted. */
  visits: 'none' | 'yesterday' | 'today';
  tier: string;
  reduce: boolean;
  /** Answers that never come, so the loader stays. */
  waits: string[];
  /** What the network can not reach. */
  lost: string[];
};
// The clock of both sides starts here: a Wednesday, 10:00 in Singapore.
export const start = '2026-12-23T02:00:00Z';
const day = (back: number) => {
  const d = new Date(Date.parse(start) - back * 86400000);
  return `${String(d.getUTCDate()).padStart(2, '0')}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${d.getUTCFullYear()}`;
};
const habit = (id: number, name: string, done = false) => ({
  id: `h${id}`,
  name,
  enabled: true,
  timezone: 'Asia/Singapore',
  notificationTime: '22:00:00',
  days: Array(7).fill(true),
  sortOrder: id,
  stake: { amount: 0, currency: 'USD' },
  version: { id: `v${id}`, version: 1, isActive: true },
  timeLeftToEodMinutes: 840,
  status: {
    currentStreak: 4,
    maxStreak: 9,
    isCompleteToday: done,
    today: day(0),
    todayStatus: done ? 'succeeded' : 'not_applicable',
    week: {},
  },
});
const overview = (habits: Json[]) => ({ usedSkip: 0, totalSkip: 3, totalDebt: '0.00', habits });
const names = ['Read a chapter', 'Drink water', 'Go for a walk', 'Stretch'];
const habits = (done: number, count = 4) => overview(names.slice(0, count).map((n, i) => habit(i + 1, n, i < done)));
const visit = (current: number, best: number, previousVisit: string | null = null) => ({
  current,
  best,
  today: day(0),
  lastVisit: day(0),
  previousVisit,
  last7Days: [6, 5, 4, 3, 2, 1, 0].map(n => ({ date: day(n), ticked: n < current, vacation: false })),
});
const visited = (current: number, best: number, previous: string | null = null) => ({
  'Visit/user-1': visit(current, best, previous),
  'Visit/user-1/streak': visit(current, best, previous),
});
const week = (states: string[]) => ({
  userId: 'user-1',
  weekStart: day(3),
  today: day(0),
  week: '2026-52',
  eligible: true,
  earnsThisWeek: true,
  balance: 2,
  cap: 5,
  days: states.map((state, i) => ({ date: day(3 - i), state })),
});
const done = { id: 'e1', habitVersionId: 'v1', paymentProcessed: false };
const plan = (tier: string) => ({
  'Subscription/user-1':
    tier === 'free'
      ? { tier: 'free', status: 'active', cancelAtPeriodEnd: false }
      : {
          tier,
          planTier: tier,
          status: 'active',
          cancelAtPeriodEnd: false,
          source: 'web',
          state: 'active',
          hasAccess: true,
          autoRenew: true,
          renewsAt: '2027-01-22T00:00:00Z',
        },
  'Subscription/user-1/cta': { tier, variant: 'neutral' },
});
const base: Record<string, Json> = {
  'User/Me/All': {
    principal: {
      id: 'user-1',
      username: 'alex',
      emailVerified: true,
      active: true,
    },
  },
  'Configuration/me': {
    principal: { id: 'cfg1', timezone: 'Asia/Singapore', defaultCharityId: 'ch1' },
    charity: { id: 'ch1', name: 'Red Cross' },
  },
  Feature: { stakes: true, quests: false },
  'Payment/user-1/consent': { hasPaymentConsent: false },
  'Habit/user-1/overview': habits(1),
  'Habit/user-1/v1/executions': done,
  'Habit/user-1/v2/executions': done,
  'Protection/user-1': { balance: 2, cap: 5 },
  'Protection/user-1/perfect-week': week([
    'perfect',
    'not_perfect',
    'perfect',
    'pending',
    'pending',
    'pending',
    'pending',
  ]),
  ...visited(40, 52),
  'Friend/user-1/today': [
    {
      userId: 'f1',
      username: 'sam',
      isSelf: false,
      date: day(0),
      doneCount: 3,
      scheduledCount: 4,
    },
    {
      userId: 'f2',
      username: 'robin',
      isSelf: false,
      date: day(0),
      doneCount: 1,
      scheduledCount: 2,
    },
  ],
  'Friend/user-1': [],
  Charity: [],
  'Charity/supported-countries': ['SG'],
  Causes: [],
  'Charity/ch1': { principal: { id: 'ch1', name: 'Red Cross' } },
  'Friend/user-1/requests': { incoming: [], outgoing: [] },
  'Vacation/user-1': [],
  'Inbox/user-1': [],
  'Inbox/user-1/unread-count': { count: 0 },
  'Penalty/user-1/owed': { total: '0.00', currency: 'USD', items: [] },
  'Subscription/plans': [
    {
      key: 'free',
      priceCents: 0,
      habitsMax: 5,
      habitsUnlimited: false,
      skipsMonthly: 3,
      vacationWindowsYearly: 0,
      freezeBase: 0,
    },
    {
      key: 'pro',
      priceCents: 499,
      habitsMax: 15,
      habitsUnlimited: false,
      skipsMonthly: 5,
      vacationWindowsYearly: 2,
      freezeBase: 3,
      features: ['proof.strava'],
      storeProductId: 'pro_monthly',
    },
    {
      key: 'ultimate',
      priceCents: 799,
      habitsUnlimited: true,
      skipsMonthly: 10,
      vacationWindowsYearly: 5,
      freezeBase: 5,
      features: ['proof.strava'],
      storeProductId: 'ultimate_monthly',
    },
  ],
  'Subscription/user-1/downgrade-preview': { tier: 'free', habitsMax: 5, habits: [] },
  'Proof/plugins': [],
};
type Given = Partial<Omit<Scene, 'name' | 'page' | 'times' | 'data'>> & {
  data?: Record<string, Json>;
};
const scene = (name: string, page: string, times: number[], { data, ...more }: Given = {}): Scene => ({
  name,
  page,
  times,
  do: [],
  visits: 'today',
  tier: 'free',
  reduce: false,
  waits: [],
  lost: [],
  ...more,
  data: { ...base, ...plan(more.tier ?? 'free'), ...data },
});
const tap = (at: number, to: string): Act => ({ at, act: 'tap', to });
// The page never gets its answer, so its loader stays.
const waits = (...waits: string[]) => ({ waits });
const shop = ['checkout_store', 'restore'];
// A plan which ends, with more habits than the next one allows.
const ending = {
  'Subscription/user-1': {
    tier: 'pro',
    planTier: 'pro',
    status: 'active',
    cancelAtPeriodEnd: true,
    source: 'google',
    state: 'active',
    hasAccess: true,
    autoRenew: false,
    accessEndsAt: '2027-01-22T00:00:00Z',
  },
  'Subscription/user-1/downgrade-preview': {
    tier: 'free',
    habitsMax: 5,
    habits: ['Read a chapter', 'Drink water', 'Go for a walk', 'Stretch', 'Sleep early', 'Call home', 'Tidy up'].map(
      (task, i) => ({ habitId: `h${i + 1}`, task, currentStreak: [4, 12, 0, 7, 1, 30, 2][i], keep: i < 5 }),
    ),
  },
  'Subscription/user-1/keep-habits': { habitIds: ['h1', 'h2', 'h3', 'h4', 'h5'] },
};
const loading = [0, 300, 400, 600, 1000, 1900, 3000, 3600];
const sheet = [600, 800, 1000, 1500, 2500, 4000, 6000];
const page = (name: string, route = name, more: Given = {}) => scene(name, route, [1200], more);
const charity = { id: 'ch1', name: 'Red Cross', countries: ['SG'] };
const friend = {
  userId: 'f1',
  username: 'sam',
  sinceUtc: '2026-10-01T00:00:00Z',
};
const pageScenes = [
  ...[
    'friends',
    'me',
    'inbox',
    'settings',
    'vacations',
    'new-vacation',
    'owed',
    'new-habit',
    'tag-inspector',
    'timezone',
    'strava-consent',
    'tag-check-in',
    'stake',
    'friend-watchers',
    'upgrade',
  ].map(name => page('page-' + name, name)),
  scene('page-activity-chooser', 'edit-habit', [1200, 2200], {
    tier: 'pro',
    do: [tap(1300, 'Complete with Strava')],
    data: {
      'Habit/user-1/h1': { id: 'v1', habitId: 'h1', version: 1, task: names[0], stake: '0.00' },
      'FriendStake/user-1/h1': { habitId: 'h1', friends: [] },
      'Strava/user-1': { connected: true },
      'Proof/plugins': [
        {
          key: 'strava',
          version: 1,
          alwaysBound: false,
          minTier: 'pro',
          settingsSchema: JSON.stringify({ properties: { sportTypes: { items: { enum: ['Run', 'Walk', 'Ride'] } } } }),
        },
      ],
      'Proof/user-1/h1': { habitId: 'h1', pluginVersion: 1, pluginKey: 'strava', settings: '{"sportTypes":["Run"]}' },
    },
  }),
  page('page-friends-full', 'friends', { data: { 'Friend/user-1': [friend] } }),
  scene('page-invite-code', 'friends', [1200, 2000], { do: [tap(1300, 'Have a code? Enter it')] }),
  scene('page-payment-consent', 'settings', [1200, 2000], { do: [tap(1300, 'Add card')] }),
  scene('page-find-email', 'email', [1200, 2000], { do: [tap(1300, 'Find your email')] }),
  page('page-inbox-full', 'inbox', {
    data: {
      'Inbox/user-1': [
        {
          id: 'i1',
          title: 'A friend joined',
          body: 'Sam is here.',
          createdAtUtc: '2026-12-23T01:00:00Z',
          kind: 'plain',
        },
      ],
    },
  }),
  page('page-owed-full', 'owed', {
    data: {
      'Penalty/user-1/owed': {
        total: '3.00',
        currency: 'USD',
        items: [
          {
            habitId: 'h1',
            habitName: names[0],
            localDate: day(1),
            amount: '3.00',
            currency: 'USD',
            charityId: 'ch1',
            charityName: charity.name,
          },
        ],
      },
    },
  }),
  scene('page-habit-flow', 'new-habit', [700, 1400, 2100, 2800, 3500], {
    data: {
      'Strava/user-1': { connected: false },
      'Proof/plugins': [{ key: 'strava', version: 1, alwaysBound: false, minTier: 'pro' }],
    },
    do: [
      { at: 500, act: 'type-habit', to: names[0] },
      tap(800, 'Next'),
      tap(1500, 'Next'),
      tap(2200, 'Next'),
      tap(2900, 'Next'),
    ],
  }),
  page('page-vacations-full', 'vacations', {
    tier: 'pro',
    data: {
      'Vacation/user-1': [
        {
          id: 'v1',
          userId: 'user-1',
          startDate: day(-2),
          endDate: day(-4),
          timezone: 'Asia/Singapore',
        },
      ],
    },
  }),
  page('page-charity', 'charity', {
    data: { 'Charity/ch1': { principal: charity } },
  }),
  page('page-charity-finder', 'charity-finder', {
    data: { Charity: [charity] },
  }),
  page('page-charity-picker', 'charity-picker', {
    data: { Charity: [charity] },
  }),
  page('page-edit-habit', 'edit-habit', {
    data: {
      'Habit/user-1/h1': {
        id: 'v1',
        habitId: 'h1',
        version: 1,
        task: names[0],
        timezone: 'Asia/Singapore',
        notificationTime: '22:00:00',
        daysOfWeek: ['Monday', 'Wednesday', 'Friday'],
        stake: '0.00',
      },
      'Charity/ch1': { principal: charity },
    },
  }),
  ...['free', 'pro'].map(tier =>
    page('page-strava-' + tier, 'strava', {
      tier,
      data: { 'Strava/user-1': { connected: false } },
    }),
  ),
  page('page-strava-active', 'strava', {
    tier: 'pro',
    data: { 'Strava/user-1': { connected: true } },
  }),
  page('page-keep-habits', 'keep-habits', {
    tier: 'pro',
    data: {
      'Subscription/user-1/downgrade-preview': {
        tier: 'free',
        habitsMax: 5,
        habits: [...names, 'Write a page', 'Practise guitar'].map((task, i) => ({
          habitId: `h${i + 1}`,
          task,
          keep: i < 5,
          currentStreak: i + 1,
        })),
      },
    },
  }),
  ...[
    'web-plans',
    'delete-warning',
    'billing-success',
    'checking-purchase',
    'status-check',
    'other-account',
    'restore',
  ].map(name => page('page-' + name, name, { tier: 'pro' })),
  ...['edit-habit', 'inbox', 'vacations', 'charity', 'strava', 'tap-complete'].map(name =>
    page('error-' + name, name, {
      data: {
        'Inbox/user-1': null,
        'Vacation/user-1': null,
        'Penalty/user-1/owed': null,
        'Charity/ch1': null,
      },
    }),
  ),
  page('error-friends', 'friends', {
    data: { 'Friend/user-1': null, 'Friend/user-1/requests': null },
  }),
  page('error-day', 'today', {
    do: [{ at: 300, act: 'open-day' }],
    data: {
      'Protection/user-1/perfect-week': null,
      'Friend/user-1/today': null,
    },
  }),
  page('error-visit', 'today', {
    do: [{ at: 300, act: 'open-visit' }],
    data: { 'Visit/user-1': null },
  }),
];
const clips = [
  'daydream',
  'butterflyFlight',
  'wave',
  'sway',
  'cheer',
  'sleepy',
  'crawl',
  'lookAround',
  'crawlNap',
  'climb',
  'swing',
  'hangNap',
];

export const scenes: Scene[] = [
  ...pageScenes,
  scene('sign-in', 'sign-in', [0, 500, 1500, 3000, 5000]),
  scene('hill-email', 'email', [0, 250, 700, 1500, 1600, 1800, 2200, 3000, 4000, 5000, 5200, 5600, 6500, 8000], {
    do: [
      { at: 1500, act: 'blur' },
      { at: 5000, act: 'bad-email' },
    ],
  }),
  scene(
    'hill-code',
    'email',
    [
      1000, 1060, 1140, 1220, 1300, 1700, 3000, 3017, 3033, 3050, 3100, 3500, 4500, 5000, 5017, 5033, 5050, 5300, 6000,
      6100, 6300, 6600, 7000, 7600, 8500,
    ],
    {
      do: [
        { at: 1000, act: 'send-code' },
        { at: 3000, act: 'wrong-code' },
        { at: 5000, act: 'right-code' },
        { at: 6000, act: 'signed-in' },
      ],
    },
  ),
  scene('hill-keyboard', 'email', [0, 300, 400, 600, 1000, 2000], { do: [{ at: 300, act: 'keyboard' }] }),
  scene('username', 'username', [0, 300, 1000, 2000, 3000, 4000, 6000, 8000]),
  scene('today-empty', 'today', [0, 200, 1000, 2000, 3000, 4000, 5000, 7000, 9000, 11000], {
    data: { 'Habit/user-1/overview': overview([]) },
  }),
  scene('today-branch', 'today', [0, 100, 300, 1000, 2500, 4000, 6000, 8000]),
  scene('today-no-sign', 'today', [0, 1400, 1500, 1600, 1750, 3000], {
    visits: 'none',
    ...waits('Visit/user-1', 'Visit/user-1/streak'),
  }),
  scene('today-landing', 'today', [0, 200, 500, 900, 1300, 1700, 2100, 2400, 2500, 2600, 3200], {
    visits: 'yesterday',
  }),
  scene('today-nap', 'today', [0, 300, 1000, 2500, 4000, 6000], { data: { 'Habit/user-1/overview': habits(4) } }),
  scene('today-done', 'today', [1000, 1050, 1150, 1300, 1500, 1800, 2200, 2400, 3000, 4500], {
    data: { 'Habit/user-1/overview': habits(0, 1), then: { 'Habit/user-1/overview': habits(1, 1) } },
    do: [{ at: 1000, act: 'tick' }],
  }),
  scene('today-week', 'today', [1000, 1050, 1150, 1300, 1500, 1700, 1900, 2100, 2300, 2400, 3000, 4500], {
    data: {
      'Habit/user-1/overview': habits(0, 1),
      then: { 'Habit/user-1/overview': habits(1, 1) },
      'Protection/user-1/perfect-week': week(['perfect', 'perfect', 'perfect', 'pending', 'rest', 'rest', 'rest']),
    },
    do: [{ at: 1000, act: 'tick' }],
  }),
  scene('day', 'today', [...sheet, 7000, 7500, 8000, 9000], { do: [{ at: 300, act: 'open-day' }] }),
  scene('day-busy', 'today', sheet, {
    do: [{ at: 300, act: 'open-day' }],
    ...waits('Protection/user-1/perfect-week', 'Friend/user-1/today'),
  }),
  scene('day-list', 'today', [1000, 4400, 4560, 4700, 5000, 6000, 8000], {
    do: [{ at: 300, act: 'open-day' }, tap(4500, 'See all 7')],
    data: {
      'Friend/user-1/today': (
        [
          ['sam', 3, 4],
          ['robin', 1, 2],
          ['kim', 2, 2],
          ['lee', 0, 3],
          ['noa', 0, 0],
          ['max', 1, 4],
          ['ira', 5, 5],
        ] as const
      ).map(([username, doneCount, scheduledCount]) => ({
        userId: username,
        username,
        isSelf: false,
        date: day(0),
        doneCount,
        scheduledCount,
      })),
    },
  }),
  // Only a new phone waits here: any other shows its own count at once.
  scene('visit-load', 'me', [0, ...sheet], {
    do: [tap(300, 'Visit streak')],
    visits: 'none',
    ...waits('Visit/user-1', 'Visit/user-1/streak'),
  }),
  scene('visit-first', 'today', sheet, { do: [{ at: 300, act: 'open-visit' }], data: visited(1, 1), visits: 'none' }),
  scene('visit-back', 'today', sheet, {
    do: [{ at: 300, act: 'open-visit' }],
    data: visited(1, 12, day(6)),
    visits: 'none',
  }),
  scene('visit-best', 'today', sheet, { do: [{ at: 300, act: 'open-visit' }], data: visited(52, 52), visits: 'none' }),
  scene('visit-mid', 'today', sheet, { do: [{ at: 300, act: 'open-visit' }] }),
  scene('demo-flight', 'demo-flight', [0, 100, 200, 400, 600, 800, 1000, 1200, 1300, 1400, 2000]),
  scene('demo-landing', 'demo-landing', [0, 200, 500, 900, 1300, 1700, 2100, 2400, 2500, 2600, 3200]),
  ...['free', 'pro', 'ultimate'].map(tier =>
    scene(`plan-${tier}`, 'subscription', [0, 500, 1500, 3000, 5000], { tier }),
  ),
  scene('plan-picker', 'plan-picker', [0, 500, 1500, 3000, 5000]),
  ...['pro', 'ultimate'].map(tier =>
    scene(`plan-change-${tier}`, 'change-plan', [0, 500, 1500, 3000, 5000], {
      tier,
    }),
  ),
  scene('load-launch', 'launch', [0, 300, 600, 1500, 3000], waits('Configuration/me', 'User/Me/All')),
  // Without a saved list, or Today shows that one and no loader.
  scene('load-today', 'today', loading, {
    data: { 'Habit/user-1/overview': undefined },
    ...waits('Habit/user-1/overview'),
  }),
  scene('load-friends', 'friends', loading, waits('Friend/user-1/today', 'Friend/user-1', 'Friend/user-1/requests')),
  scene('load-me', 'me', loading, waits('Configuration/me')),
  scene('load-inbox', 'inbox', loading, waits('Inbox/user-1')),
  scene('load-vacations', 'vacations', loading, waits('Vacation/user-1')),
  scene(
    'load-new-vacation',
    'new-vacation',
    loading,
    waits('the timezone of the phone', 'Vacation/user-1', 'Subscription/user-1', 'Subscription/plans'),
  ),
  scene('load-charity', 'charity', loading, waits('Charity/ch1')),
  scene('load-strava', 'strava', loading, waits('Strava/user-1')),
  scene('load-owed', 'owed', loading, waits('Penalty/user-1/owed')),
  scene('load-edit-habit', 'edit-habit', loading, waits('Habit/user-1/h1')),
  scene('load-settings', 'settings', loading, waits('Configuration/me')),
  scene('load-tap', 'tap-complete', loading, waits('NfcTag/user-1/abc123')),
  // No answer is a 404: the page that says so.
  ...(
    [
      ['today', 'Habit/user-1/overview'],
      ['owed', 'Penalty/user-1/owed'],
    ] as const
  ).map(([page, path]) => scene(`error-${page}`, page, [17, 300, 1000], { data: { [path]: null } })),
  scene('error-sheet', 'today', [500, 600, 1000, 2000], { do: [{ at: 300, act: 'open-error' }] }),
  scene('error-toast', 'today', [1000, 1300, 2000, 4000], {
    data: { 'Habit/user-1/overview': habits(0, 1), 'Habit/user-1/v1/executions': undefined },
    do: [{ at: 1000, act: 'tick' }],
  }),
  // The sheets without a network.
  scene('visit-offline', 'today', sheet, {
    do: [{ at: 300, act: 'open-visit' }],
    visits: 'yesterday',
    lost: ['Visit/user-1', 'Visit/user-1/streak'],
  }),
  scene('day-offline', 'today', sheet, {
    do: [{ at: 300, act: 'open-day' }],
    lost: ['Protection/user-1/perfect-week', 'Friend/user-1/today'],
  }),
  // What Today does once its sheet is gone.
  scene('visit-close', 'today', [2900, 3100, 3300, 3600, 4000, 4600, 5400, 6500], {
    do: [
      { at: 300, act: 'open-visit' },
      { at: 3000, act: 'close' },
    ],
    visits: 'yesterday',
  }),
  scene('day-again', 'today', [3000, 3300, 3700, 4200, 4600, 5000, 5500, 6500, 7500, 9000], {
    do: [
      { at: 300, act: 'open-day' },
      { at: 3000, act: 'close' },
      { at: 4000, act: 'open-day' },
    ],
  }),
  // The phone asks for less motion.
  scene('still-hill', 'email', [0, 700, 1600, 3000], {
    reduce: true,
    do: [{ at: 1500, act: 'send-code' }],
  }),
  scene('still-today', 'today', [0, 200, 1000, 3000], { reduce: true, visits: 'yesterday' }),
  scene('still-done', 'today', [1000, 1100, 1500, 2400, 4000], {
    reduce: true,
    data: { 'Habit/user-1/overview': habits(0, 1), then: { 'Habit/user-1/overview': habits(1, 1) } },
    do: [{ at: 1000, act: 'tick' }],
  }),
  scene('still-day', 'today', [400, 600, 1500, 4000], { reduce: true, do: [{ at: 300, act: 'open-day' }] }),
  scene('still-visit', 'today', [400, 600, 1500, 4000], {
    reduce: true,
    data: visited(52, 52),
    visits: 'none',
    do: [{ at: 300, act: 'open-visit' }],
  }),
  scene('still-plan', 'plan-picker', [0, 1500, 3000], { reduce: true }),
  scene('still-load', 'inbox', [0, 400, 1900], { reduce: true, ...waits('Inbox/user-1') }),
  // Where money is asked for or given back.
  ...(
    [
      ['checking', 'free'],
      ['done', 'pro'],
      ['waiting', 'free'],
      ['browser', 'free'],
      ['unsure', 'free'],
      ['failed', 'free'],
      ['other', 'free'],
    ] as const
  ).map(([page, tier]) => scene(`pay-${page}`, `pay-${page}`, [0, 1000], { tier })),
  scene('upgrade', 'today', [500, 600, 1000, 3000], {
    data: {
      'Habit/user-1/overview': overview([...names, 'Zorb'].map((n, i) => habit(i + 1, n))),
      'Subscription/user-1/cta': { tier: 'free', variant: 'subscribe', allowedActions: shop },
    },
    do: [{ at: 300, act: 'open-upgrade' }],
  }),
  scene('keep-notice', 'today', [500, 600, 1000], { data: ending, do: [{ at: 300, act: 'keep-notice' }] }),
  scene('keep-habits', 'keep-habits', [0, 1000], { data: ending }),
  scene('keep-saved', 'keep-habits', [1000, 1500], { data: ending, do: [tap(300, 'Save choices')] }),
  scene('delete-plan', 'delete-warning', [0, 1000], {
    data: {
      'Subscription/user-1': { ...ending['Subscription/user-1'], cancelAtPeriodEnd: false, autoRenew: true },
    },
  }),
  scene('delete-ending', 'delete-warning', [0, 1000], { data: ending }),
  scene('plan-hint', 'today', [0, 500, 1000, 3000], {
    data: {
      'Habit/user-1/overview': habits(4),
      'Subscription/user-1/cta': { tier: 'free', variant: 'subscribe', allowedActions: shop },
    },
  }),
  scene('plan-thanks', 'today', [0, 500, 1000, 3000], { tier: 'pro', data: { 'Habit/user-1/overview': habits(4) } }),
  scene('strava-connect', 'strava', [500, 1200, 2100, 2500, 3000], {
    tier: 'pro',
    data: { 'Strava/user-1': { connected: false } },
    do: [tap(800, 'Connect with Strava'), tap(1600, 'Connect with Strava')],
    ...waits('Strava/connect-url/user-1'),
  }),
  scene('sticker-scan', 'tag-inspector', [500, 1000, 1300, 1700, 2200], {
    do: [tap(800, 'Scan a tag')],
  }),
  ...clips.map(clip =>
    scene(
      `clip-${clip}`,
      'gallery',
      clip === 'wave' ? [0, 500, 1200, 2000, 3000, 4500, 6000] : [500, 560, 650, 800, 1000, 1500, 2500, 4000, 6000],
      { do: clip === 'wave' ? [] : [tap(500, clip)] },
    ),
  ),
  scene(
    'clip-changes',
    'gallery',
    [
      1000, 1100, 1200, 1350, 3000, 3100, 3200, 3350, 5000, 5100, 5200, 5350, 6500, 6600, 6700, 6900, 8000, 8100, 8300,
      9000,
    ],
    {
      do: [tap(1000, 'cheer'), tap(3000, 'crawl'), tap(5000, 'climb'), tap(6500, 'swing'), tap(8000, 'climb')],
    },
  ),
];
if (import.meta.main) await Bun.write(join(import.meta.dir, 'out/scenes.json'), JSON.stringify(scenes, null, 1));
