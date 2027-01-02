import type { VacationRes } from '../../api/zinc';
import { tryParseStandardDate } from '../../core/dateFormat';

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const weekdays = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
export function dateRange(s: Date, e: Date) {
  const day = (d: Date) => `${weekdays[d.getDay()].slice(0, 3)} ${d.getDate()}`;
  const same = s.getMonth() === e.getMonth() && s.getFullYear() === e.getFullYear();
  const from = same ? day(s) : `${day(s)} ${months[s.getMonth()]}`;
  const year = e.getFullYear() === new Date().getFullYear() ? '' : ` ${e.getFullYear()}`;
  return `${from} – ${day(e)} ${months[e.getMonth()]}${year}`;
}
export const longDate = (d: Date) => `${weekdays[d.getDay()]} ${d.getDate()} ${months[d.getMonth()]}`;
export const timezoneLabel = (s: string) => s.split('/').at(-1)?.replaceAll('_', ' ') ?? s;
export function days(s: Date, e: Date) {
  const day = (d: Date) => Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
  return (day(e) - day(s)) / 86400000 + 1;
}
export const daysLabel = (n: number) => `${n} day${n === 1 ? '' : 's'}`;
export function vacationDates(v: VacationRes) {
  const s = tryParseStandardDate(v.startDate),
    e = tryParseStandardDate(v.endDate);
  return {
    end: e,
    title: s && e ? dateRange(s, e) : 'Unknown dates',
    subtitle: [s && e ? daysLabel(days(s, e)) : null, v.timezone ? timezoneLabel(v.timezone) : null]
      .filter(Boolean)
      .join(' · '),
  };
}
