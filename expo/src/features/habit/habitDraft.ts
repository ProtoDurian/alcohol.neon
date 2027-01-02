import type { FriendWatcherRes } from '../../api/zinc';

export const weekDays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const weekdays = weekDays.slice(0, 5);
const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
export const maxStakeCents = 1000000;
const offsets = [0, 5, 15, 30, 60];
export function offsetsFor(time: number) {
  return offsets.filter(offset => offset <= time);
}
export function offsetLabel(offset: number) {
  return offset === 0 ? 'At habit time' : `${offset} min before`;
}
export function leadFromClocks(time: number | null, reminder: number | null) {
  if (time === null || reminder === null) return null;
  const gap = time - reminder;
  return offsets.includes(gap) ? gap : null;
}
export function wire(time: number | null, seconds = false) {
  if (time === null) return null;
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(Math.floor(time / 60))}:${pad(time % 60)}${seconds ? ':00' : ''}`;
}
export function parseTime(value?: string | null) {
  const match = /^(\d{1,2}):(\d{1,2})/.exec(value ?? '');
  if (!match || Number(match[1]) >= 24 || Number(match[2]) >= 60) return null;
  return Number(match[1]) * 60 + Number(match[2]);
}
export function clock(time: number) {
  const date = new Date(2000, 0, 1, 0, time);
  return date.toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
}
export function reminderSummary(time: number | null, reminder: number | null, lead: number | null, format = clock) {
  if (lead !== null && time !== null && lead <= time) return `${offsetLabel(lead)} · ${format(time - lead)}`;
  return reminder === null ? 'Off' : `Fixed · ${format(reminder)}`;
}
export function followHabitTime(time: number | null, reminder: number | null, lead: number | null, format = clock) {
  if (lead === null) {
    if (time === null || reminder === null) return { reminder, lead, notice: null };
    const gap = leadFromClocks(time, reminder);
    const notice =
      gap === null
        ? 'Your existing reminder stays fixed. Tap Reminder time to replace it.'
        : `Reminder now follows your habit: ${reminderSummary(time, reminder, gap, format)}`;
    return { reminder, lead: gap, notice };
  }
  if (time === null) return { reminder: null, lead: null, notice: 'Reminder off. You can set a fixed time.' };
  if (time < lead)
    return { reminder: null, lead: null, notice: 'Reminder off. Choose a shorter lead time to stay on the same day.' };
  return { reminder: time - lead, lead, notice: null };
}
export function centsOf(text: string) {
  if (!/^\d{1,5}(\.\d{0,2})?$|^\.\d{1,2}$/.test(text)) return null;
  const [whole, fraction = ''] = text.split('.');
  return Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
}
export function cash(cents: number) {
  const whole = String(Math.floor(cents / 100)).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  return `US$${whole}.${String(cents % 100).padStart(2, '0')}`;
}
export function usd(cents: number) {
  return cash(cents).replace(/\.00$/, '');
}
export function zoneCity(zone: string) {
  return zone.split('/').pop()?.replaceAll('_', ' ') ?? '';
}
export function weekday(date: Date) {
  return weekDays[(date.getDay() + 6) % 7];
}
export function shortDate(date: Date) {
  return `${weekday(date).slice(0, 3)} ${date.getDate()} ${months[date.getMonth()]}`;
}
export function dayDate(date: Date) {
  return `${weekday(date).slice(0, 3)}, ${months[date.getMonth()]} ${date.getDate()}`;
}
export function leftToday(now: Date) {
  const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
  const minutes = Math.ceil(Math.floor((midnight.getTime() - now.getTime()) / 1000) / 60);
  const left = minutes < 60 ? `${minutes} min` : `${Math.floor(minutes / 60)} h ${minutes % 60} min`;
  return `${left} left to check in today.`;
}
export class HabitDraft {
  name = '';
  picture: string | null = null;
  days = new Set(weekdays);
  habitTime: number | null = null;
  reminder: number | null = null;
  reminderOffset: number | null = null;
  strava: string[] = [];
  tagId: string | null = null;
  tagWritten = false;
  tagMovesFrom: string | null = null;
  stakeCents = 0;
  charityId: string | null = null;
  charityName: string | null = null;
  friends: FriendWatcherRes[] = [];
  get staked() {
    return this.stakeCents > 0;
  }
  get dirty() {
    return !!(
      this.name.trim() ||
      this.picture !== null ||
      this.daysLabel !== 'Weekdays' ||
      this.habitTime !== null ||
      this.reminder !== null ||
      this.strava.length ||
      this.tagId !== null ||
      this.charityId !== null ||
      this.staked ||
      this.friends.length
    );
  }
  setHabitTime(time: number | null) {
    this.habitTime = time;
    const moved = followHabitTime(time, this.reminder, this.reminderOffset);
    this.reminder = moved.reminder;
    this.reminderOffset = moved.lead;
    return moved.notice;
  }
  setReminderOffset(offset: number) {
    if (this.habitTime === null || offset > this.habitTime) return;
    this.reminderOffset = offset;
    this.reminder = this.habitTime - offset;
  }
  setCustomReminder(time: number | null) {
    this.reminder = time;
    this.reminderOffset = null;
  }
  get daysLabel() {
    if (this.days.size === 7) return 'Daily';
    if (this.days.size === 5 && weekdays.every(day => this.days.has(day))) return 'Weekdays';
    if (this.days.size === 2 && this.days.has('Saturday') && this.days.has('Sunday')) return 'Weekends';
    return weekDays
      .filter(day => this.days.has(day))
      .map(day => day.slice(0, 3))
      .join(', ');
  }
  proofLabel(sportLabel: (type: string) => string) {
    return [...(this.tagId ? ['Scan tag'] : []), ...this.strava.map(sportLabel), 'Check in'].join(' or ');
  }
  firstDay(today: Date) {
    for (let i = 0; i < 7; i++) {
      const date = new Date(today.getFullYear(), today.getMonth(), today.getDate() + i);
      if (this.days.has(weekday(date))) return date;
    }
    return today;
  }
}
