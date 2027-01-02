import { files, type Storage } from '../config/storage';
import type { TimezoneSettledCheck } from '../data/contracts';
export function shouldSyncTimezone({
  followPhone,
  deviceTimezone,
  configuredTimezone,
}: {
  followPhone: boolean;
  deviceTimezone?: string | null;
  configuredTimezone?: string | null;
}) {
  return followPhone && !!deviceTimezone && deviceTimezone !== configuredTimezone;
}
let readTimezone = () => Intl.DateTimeFormat().resolvedOptions().timeZone;
export function setTimezoneReader(reader: () => string) {
  readTimezone = reader;
}
export async function deviceTimezone() {
  try {
    return readTimezone() || null;
  } catch {
    return null;
  }
}
export class TimezonePreference {
  constructor(private storage: Storage = files) {}
  async loadFollowPhone() {
    try {
      return JSON.parse((await this.storage.read('timezone_preference')) ?? '{}').followPhone !== false;
    } catch {
      return true;
    }
  }
  saveFollowPhone(followPhone: boolean) {
    return this.storage.write('timezone_preference', JSON.stringify({ followPhone }));
  }
}
export function timezoneSettledMessage(timezone: string, settled: TimezoneSettledCheck[]) {
  if (!settled.length) return null;
  const rank = (status: string) => (status === 'vacation' ? 0 : status === 'frozen' ? 1 : 2);
  const byDate = new Map<number, string>();
  for (const { date, status } of settled) {
    const key = date.getTime();
    const current = byDate.get(key);
    if (current === undefined || rank(status) > rank(current)) byDate.set(key, status);
  }
  const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  const place = timezone.split('/').at(-1)?.replaceAll('_', ' ');
  const sentences = [...byDate]
    .sort(([a], [b]) => a - b)
    .map(([date, status]) => {
      const day = days[new Date(date).getDay()];
      if (status === 'vacation') return `${day} had already ended there, so your vacation covered it.`;
      if (status === 'frozen') return `${day} had already ended there, so a freeze covered it.`;
      return `${day} had already ended there and no freeze was left, so it was missed.`;
    });
  return `Your timezone changed to ${place}. ${sentences.join(' ')}`;
}
