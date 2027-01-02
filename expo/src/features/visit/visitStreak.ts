export type VisitVacation = { start: Date; end: Date };
export const dateOnly = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
export const plusDays = (d: Date, n: number) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
export function visitToday(zone: string | null | undefined, now: Date) {
  if (zone)
    try {
      const parts = new Intl.DateTimeFormat('en-US', {
        timeZone: zone,
        year: 'numeric',
        month: 'numeric',
        day: 'numeric',
      }).formatToParts(now);
      const read = (name: string) => Number(parts.find(p => p.type === name)?.value);
      return new Date(read('year'), read('month') - 1, read('day'));
    } catch {
      /* Unknown timezone uses the phone date. */
    }
  return dateOnly(now);
}
export function computeVisitStreak(dates: Iterable<Date>, now: Date, vacations: VisitVacation[] = []) {
  const today = dateOnly(now);
  const visits = new Set(Array.from(dates, d => dateOnly(d).getTime()));
  const sorted = [...visits].sort((a, b) => a - b).map(t => new Date(t));
  const away = vacations.map(v => ({ start: dateOnly(v.start), end: dateOnly(v.end) }));
  const onVacation = (d: Date) => away.some(v => v.start <= d && d <= v.end);
  function bridged(from: Date, to: Date) {
    for (let day = plusDays(from, 1); day < to; day = plusDays(day, 1)) if (!onVacation(day)) return false;
    return true;
  }
  let run = 0,
    best = 0,
    start = today;
  for (const [i, date] of sorted.entries()) {
    if (i && bridged(sorted[i - 1], date)) run++;
    else {
      run = 1;
      start = date;
    }
    best = Math.max(best, run);
  }
  const lastVisit = sorted.at(-1) ?? null,
    previousVisit = sorted.at(-2) ?? null;
  const current = lastVisit && bridged(lastVisit, today) ? run : 0;
  const daysOff =
    lastVisit && previousVisit ? Math.round((lastVisit.getTime() - previousVisit.getTime()) / 86400000) - 1 : 0;
  const last7Days = Array.from({ length: 7 }, (_, i) => {
    const date = plusDays(today, i - 6);
    return { date, ticked: current > 0 && date >= start && visits.has(date.getTime()), vacation: onVacation(date) };
  });
  return { today, current, best, lastVisit, previousVisit, daysOff, last7Days };
}
export type VisitStreak = ReturnType<typeof computeVisitStreak>;
export const visitNumber = (n: number) => n.toLocaleString('en-US');
export function visitNumberSize(n: number, at: 'page' | 'card' | 'row' | 'line') {
  const i = Math.min(3, Math.max(0, String(Math.abs(n)).length - 2));
  return { page: [150, 100, 64, 52], card: [42, 42, 34, 30], row: [28, 28, 24, 22], line: [25, 25, 22, 22] }[at][i];
}
export function visitSheetState(s: VisitStreak | null, best: number, offline: boolean) {
  if (!s) return { line: 'Getting your streak…', clip: 'sleepy' } as const;
  if (offline) return { line: 'Saved on this phone.', clip: 'daydream' } as const;
  if (s.current === 1 && s.daysOff > 0) return { line: 'Welcome back! Day 1 again.', clip: 'wave' } as const;
  if (s.current > 1 && s.current >= best) return { line: 'Your best yet!', clip: 'cheer' } as const;
  return { line: `Come back tomorrow for day ${visitNumber(s.current + 1)}.`, clip: 'daydream' } as const;
}
