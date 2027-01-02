import { expect, test } from 'bun:test';
import { Err, Ok, Problem } from '../../src/core/problem';
import {
  cash,
  centsOf,
  followHabitTime,
  HabitDraft,
  leadFromClocks,
  leftToday,
  maxStakeCents,
  offsetsFor,
  reminderSummary,
  shortDate,
} from '../../src/features/habit/habitDraft';
import { habitPictureKeys, pictureByKey, shownPicture, suggestPicture } from '../../src/features/habit/habitPicture';
import { createHabit, finishHabit, holds, requestFor } from '../../src/features/habit/saveHabit';
import type { SessionController } from '../../src/session/controller';

const t = (hour: number, minute = 0) => hour * 60 + minute;
const clock = (time: number) => `${Math.floor(time / 60)}:${String(time % 60).padStart(2, '0')}`;
test('reminder offsets stay on the same day and follow the habit', () => {
  expect(offsetsFor(20)).toEqual([0, 5, 15]);
  const d = new HabitDraft();
  d.habitTime = t(8);
  d.setReminderOffset(15);
  expect(d.reminder).toBe(t(7, 45));
  expect(d.setHabitTime(t(9, 30))).toBeNull();
  expect(d.reminder).toBe(t(9, 15));
  expect(d.setHabitTime(10)).toBe('Reminder off. Choose a shorter lead time to stay on the same day.');
  expect(d.reminder).toBeNull();
  d.setCustomReminder(t(6));
  d.setHabitTime(t(20));
  expect(d.reminder).toBe(t(6));
});
test('exact gaps only, including zero and midnight', () => {
  for (const [habit, reminder, gap] of [
    [420, 405, 15],
    [480, 465, 15],
    [10, 5, 5],
    [420, 420, 0],
    [420, 360, 60],
  ])
    expect(leadFromClocks(habit, reminder)).toBe(gap);
  expect(leadFromClocks(420, 400)).toBeNull();
  expect(leadFromClocks(420, 435)).toBeNull();
  expect(leadFromClocks(5, 1430)).toBeNull();
  expect(leadFromClocks(null, 405)).toBeNull();
  expect(leadFromClocks(420, null)).toBeNull();
  expect(leadFromClocks(null, null)).toBeNull();
  expect(followHabitTime(480, 405, 15)).toEqual({ reminder: 465, lead: 15, notice: null });
  expect(followHabitTime(null, 405, 15)).toEqual({
    reminder: null,
    lead: null,
    notice: 'Reminder off. You can set a fixed time.',
  });
  expect(followHabitTime(15, null, 15).reminder).toBe(0);
  expect(followHabitTime(480, 400, null)).toEqual({
    reminder: 400,
    lead: null,
    notice: 'Your existing reminder stays fixed. Tap Reminder time to replace it.',
  });
  expect(followHabitTime(420, 405, null, clock)).toEqual({
    reminder: 405,
    lead: 15,
    notice: 'Reminder now follows your habit: 15 min before · 6:45',
  });
  expect(followHabitTime(null, 400, null).reminder).toBe(400);
  expect(followHabitTime(480, null, null).reminder).toBeNull();
});
test('summary reads off, a lead or fixed time', () => {
  expect(reminderSummary(420, null, null, clock)).toBe('Off');
  expect(reminderSummary(null, null, null, clock)).toBe('Off');
  expect(reminderSummary(420, 420, 0, clock)).toBe('At habit time · 7:00');
  expect(reminderSummary(420, 405, 15, clock)).toBe('15 min before · 6:45');
  expect(reminderSummary(480, 405, 15, clock)).toBe('15 min before · 7:45');
  expect(reminderSummary(420, 390, null, clock)).toBe('Fixed · 6:30');
  expect(reminderSummary(null, 390, null, clock)).toBe('Fixed · 6:30');
});
test('first scheduled day and time left to midnight', () => {
  const draft = new HabitDraft();
  draft.days = new Set(['Saturday', 'Sunday']);
  expect(shortDate(new Date(2026, 11, 19))).toBe('Sat 19 Dec');
  draft.tagId = 'tag';
  draft.strava = ['Run'];
  expect(draft.proofLabel(type => type)).toBe('Scan tag or Run or Check in');
  expect(draft.firstDay(new Date(2026, 11, 16, 23))).toEqual(new Date(2026, 11, 19));
  expect(leftToday(new Date(2026, 11, 16, 23, 50))).toBe('10 min left to check in today.');
  expect(leftToday(new Date(2026, 11, 16, 22, 59, 30))).toBe('1 h 1 min left to check in today.');
});
test('typed dollars become cents', () => {
  expect(centsOf('5')).toBe(500);
  expect(centsOf('0.01')).toBe(1);
  expect(centsOf('10.5')).toBe(1050);
  expect(centsOf('10000')).toBe(maxStakeCents);
  expect(centsOf('1.234')).toBeNull();
  expect(centsOf('123456')).toBeNull();
  expect(cash(maxStakeCents)).toBe('US$10,000.00');
});
test('whole words, one final s and first matching picture', () => {
  const cases = {
    'Walk the dog': 'dog',
    'No phone before bed': 'offline',
    runs: 'run',
    'Jog 5K!': 'run',
    workouts: 'gym',
    'Lift weights': 'gym',
    Mindfulness: 'meditate',
    'Stretch before bed': 'stretch',
    'Walk 10k steps': 'walk',
    'Walk after lunch': 'walk',
    'Read before bed': 'read',
    'Read 10 pages': 'read',
    'Drink water at lunch': 'water',
    'Practise drums': 'music',
    'Wake at 6': 'wake',
    'Cook dinner': 'cook',
    'Plan brunch': 'default',
    'Call my stepson': 'default',
    'Bedazzle a jacket': 'default',
    runss: 'default',
    '': 'default',
    '  !! ': 'default',
  };
  for (const [name, key] of Object.entries(cases)) expect(suggestPicture(name)).toBe(key);
  expect(shownPicture('gym', 'Read 10 pages')).toBe('gym');
  expect(shownPicture(null, 'Walk the dog')).toBe('dog');
  expect(shownPicture('', 'Evening run')).toBe('run');
  expect(shownPicture('surfing', 'Evening run')).toBe('default');
  expect(habitPictureKeys.length).toBe(17);
  expect(new Set(habitPictureKeys).size).toBe(17);
  expect(habitPictureKeys.at(-1)).toBe('default');
  for (const key of habitPictureKeys) expect(pictureByKey(key)?.key).toBe(key);
});
test('keep an unknown saved picture and old stake, send the original zone and canonical days', () => {
  const draft = new HabitDraft();
  draft.name = ' Run ';
  draft.picture = 'unknown';
  draft.days = new Set(['Friday', 'Monday']);
  draft.habitTime = 420;
  draft.reminder = 405;
  draft.charityId = 'charity';
  const req = { ...requestFor(draft, 'Asia/Singapore', '5.00'), enabled: false };
  expect(req).toEqual({
    task: 'Run',
    pictureKey: null,
    daysOfWeek: ['Monday', 'Friday'],
    habitTime: '07:00',
    notificationTime: '06:45:00',
    stake: '5.00',
    charityId: 'charity',
    timezone: 'Asia/Singapore',
    enabled: false,
  });
  expect(
    holds({ ...req, id: 'v', habitId: 'h', version: 1, pictureKey: 'unknown', stake: '5', habitTime: '07:00:00' }, req),
  ).toBeTrue();
  draft.picture = null;
  expect(requestFor(draft, 'UTC').pictureKey).toBe('run');
  draft.picture = 'dog';
  expect(requestFor(draft, 'UTC').pictureKey).toBe('dog');
});

test('each habit picture has a bundled asset', async () => {
  for (const key of habitPictureKeys) {
    const asset = key === 'default' ? 'brand/wisp/sit.webp' : `${key}.webp`;
    expect(await Bun.file(new URL(`../../assets/${asset}`, import.meta.url)).exists()).toBeTrue();
  }
});

test('recover creation by new id and report accessory failures independently', async () => {
  const draft = new HabitDraft();
  draft.name = 'Walk';
  draft.strava = ['Walk'];
  draft.tagId = 'tag';
  const session = {
    habits: {
      create: async () => new Err(new Problem('Timeout', { status: 503 })),
      overview: async () =>
        new Ok({
          habits: [
            { name: 'Walk', id: 'old', version: { id: 'v1' } },
            { name: 'Walk', id: 'new', version: { id: 'v2' } },
          ],
        }),
    },
    proofs: { bind: async () => new Err(Problem.local('Strava failed')) },
    nfcTags: { link: async () => new Err(new Problem('Other account', { status: 409 })) },
  } as unknown as SessionController;
  expect(await createHabit(session, 'user', draft, new Set(['old']))).toEqual({ id: 'new', version: 'v2' });
  expect(await finishHabit(session, 'user', 'new', draft)).toEqual({
    failed: ['Strava didn’t connect. Connect it in Edit.'],
    link: 'otherAccount',
  });
});
