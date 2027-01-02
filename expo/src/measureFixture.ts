import type { HabitOverviewResponse } from './api/zinc';
import type { Summary } from './features/dashboard/summary';

const names = [
  'Drink water',
  'Go for a walk',
  'Read',
  'Stretch',
  'Meditate',
  'Write in my journal',
  'Run',
  'Sleep early',
  'Cook dinner',
  'Practise guitar',
  'Water the plants',
  'Plan tomorrow',
];

export const measuredHabit = '3';

export const measureSummary: Pick<Summary, 'week' | 'friends'> = {
  week: {
    days: ['perfect', 'perfect', 'pending', 'pending', 'pending', 'pending', 'pending'],
    today: 2,
    earns: true,
  },
  friends: [
    { name: 'Alex', percent: 50, rest: false },
    { name: 'Sam', percent: 75, rest: false },
  ],
};

const habits = names.map((name, index) => {
  const id = String(index);
  const done = index < 3;
  return {
    id,
    name,
    enabled: true,
    days: Array(7).fill(true),
    sortOrder: index,
    version: { id, version: 1, isActive: true },
    stake: { amount: 0 },
    timeLeftToEodMinutes: 120,
    status: {
      today: '09-11-2026',
      todayStatus: done ? 'succeeded' : 'not_applicable',
      currentStreak: index + 1,
      maxStreak: index + 1,
      isCompleteToday: done,
      week: {},
    },
  };
});

export function measureOverview(ticked: boolean): HabitOverviewResponse {
  return {
    totalSkip: 3,
    usedSkip: 0,
    habits: habits.map(habit =>
      ticked && habit.id === measuredHabit
        ? { ...habit, status: { ...habit.status, todayStatus: 'succeeded', isCompleteToday: true } }
        : habit,
    ),
  };
}
