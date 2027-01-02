import type { HabitOverviewHabitRes as Habit } from '../api/zinc';
import { planReminders, reminderDay } from './reminderPlan';

const channelId = 'habit_reminders';
const testId = '999999';

export type Reminder = { id: string; title: string; body: string; day: string; at: Date | null };
export interface ReminderPlatform {
  requestPermission(): Promise<boolean>;
  schedule(reminder: Reminder): Promise<void>;
  pending(): Promise<{ id: string; day: unknown }[]>;
  cancel(id: string): Promise<void>;
  cancelAll(): Promise<void>;
}

// Loaded on first use, so logic that only imports this file runs without a phone.
const expo = () => require('expo-notifications') as typeof import('expo-notifications');

let prepared: Promise<unknown> | undefined;
function prepare() {
  prepared ??= (async () => {
    const n = expo();
    n.setNotificationHandler({
      handleNotification: async notification => {
        // A push with no words only carries data.
        const shown = !!(notification.request.content.title || notification.request.content.body);
        return { shouldShowBanner: shown, shouldShowList: shown, shouldPlaySound: shown, shouldSetBadge: false };
      },
    });
    await n.setNotificationChannelAsync(channelId, {
      name: 'Habit reminders',
      description: 'Daily reminders to do your habits',
      importance: n.AndroidImportance.HIGH,
    });
  })();
  return prepared;
}

const phone: ReminderPlatform = {
  async requestPermission() {
    await prepare();
    const n = expo();
    if ((await n.getPermissionsAsync()).granted) return true;
    return (await n.requestPermissionsAsync()).granted;
  },
  async schedule({ id, title, body, day, at }) {
    await prepare();
    const n = expo();
    await n.scheduleNotificationAsync({
      identifier: id,
      content: { title, body, data: { day, local: true } },
      trigger: at ? { type: n.SchedulableTriggerInputTypes.DATE, date: at, channelId } : { channelId },
    });
  },
  async pending() {
    const all = await expo().getAllScheduledNotificationsAsync();
    return all.map(r => ({ id: r.identifier, day: r.content.data?.day }));
  },
  cancel: id => expo().cancelScheduledNotificationAsync(id),
  async cancelAll() {
    await expo().cancelAllScheduledNotificationsAsync();
    await expo().dismissAllNotificationsAsync();
  },
};

export class NotificationService {
  static readonly instance = new NotificationService();
  private readonly now: () => Date;
  private readonly platform: ReminderPlatform;
  private asked = false;

  constructor({ now = () => new Date(), platform = phone }: { now?: () => Date; platform?: ReminderPlatform } = {}) {
    this.now = now;
    this.platform = platform;
  }

  requestPermission() {
    return this.platform.requestPermission();
  }

  async syncHabits(
    habits: Habit[],
    {
      isCurrent = () => true,
      todayStatus,
    }: { isCurrent?: () => boolean; todayStatus?: (habit: Habit) => string | null | undefined } = {},
  ) {
    if (!isCurrent()) return;
    // Once per run: with notifications off, each request opens the system screen.
    if (!this.asked) {
      this.asked = true;
      await this.requestPermission();
    }
    if (!isCurrent()) return;
    await this.platform.cancelAll();
    let id = 0;
    for (const r of planReminders(habits, { now: this.now(), todayStatus })) {
      if (!isCurrent()) return;
      // One may lapse mid-sync.
      if (r.at.instant <= this.now()) continue;
      await this.platform.schedule({
        id: String(id++),
        title: r.title,
        body: r.body,
        day: reminderDay(r.habit.id ?? '', r.at),
        at: r.at.instant,
      });
    }
  }

  async showNow({
    title = 'Test notification',
    body = 'If you can see this, notifications work 🎉',
  }: {
    title?: string;
    body?: string;
  } = {}) {
    await this.requestPermission();
    await this.platform.schedule({ id: testId, title, body, day: '', at: null });
  }

  async cancelDay(habitId: string, localDate: string) {
    const day = `${habitId}|${localDate}`;
    for (const r of await this.platform.pending()) if (r.day === day) await this.platform.cancel(r.id);
  }

  cancelAll() {
    return this.platform.cancelAll();
  }
}
