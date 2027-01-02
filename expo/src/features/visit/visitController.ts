import type { VisitStreakRes } from '../../api/zinc';
import { files, type Storage } from '../../config/storage';
import { formatStandardDate, tryParseStandardDate } from '../../core/dateFormat';
import type { SessionController } from '../../session/controller';
import { Changes } from '../dashboard/changes';
import { computeVisitStreak, plusDays, type VisitStreak, type VisitVacation, visitToday } from './visitStreak';

export class VisitGreeting {
  constructor(
    readonly streak: VisitStreak,
    readonly first: boolean,
    readonly offline: boolean,
    readonly counted = false,
  ) {}
  get count() {
    return this.streak.current;
  }
  get from() {
    return this.count > 1 && !this.counted ? this.count - 1 : this.count;
  }
  get legend() {
    return this.first ? 'New: visit streak' : 'Visit streak';
  }
  subtitle(hour: number) {
    if (this.first) return 'Habit streaks stay separate.';
    if (this.offline) return 'Saved on this phone.';
    const off = this.count === 1 ? this.streak.daysOff : 0;
    if (off === 1) return 'Welcome back after 1 day off.';
    if (off > 1) return `Welcome back after ${off} days away.`;
    return hour < 12 ? 'Good morning!' : hour < 18 ? 'Good afternoon!' : 'Good evening!';
  }
}
type Session = Pick<SessionController, 'userId' | 'visits' | 'config'> & {
  vacations: Pick<SessionController['vacations'], 'list'>;
};
export class VisitController extends Changes {
  greeting: VisitGreeting | null = null;
  streak: VisitStreak | null = null;
  private waiting = false;
  private savedBest = 0;
  private lastOpen: string | null = null;
  private dates = new Set<string>();
  private queue = new Set<string>();
  private vacations: VisitVacation[] = [];
  private ready: Promise<void> | null = null;
  private pending = Promise.resolve();
  private readonly uid: string | null;
  constructor(
    private session: Session,
    private now = () => new Date(),
    private storage: Storage = files,
  ) {
    super();
    this.uid = session.userId;
  }
  get loading() {
    return !this.streak || this.waiting;
  }
  get best() {
    return Math.max(this.savedBest, this.streak?.best ?? 0);
  }
  get daysUsed() {
    return Math.max(this.best, this.dates.size);
  }
  get today() {
    return visitToday(this.session.config?.timezone, this.now());
  }
  private async read() {
    try {
      const store = JSON.parse((await this.storage.read('visits')) ?? 'null');
      if (!store || store.userId !== this.uid) return;
      const dates = (values: string[]) => new Set(values.filter(v => tryParseStandardDate(v)));
      const away: VisitVacation[] = [];
      for (const [a, b] of store.vacations) {
        const start = tryParseStandardDate(a),
          end = tryParseStandardDate(b);
        if (start && end) away.push({ start, end });
      }
      const queue = dates(store.queue),
        history = dates(store.dates);
      this.dates = history;
      this.queue = queue;
      this.vacations = away;
      this.lastOpen = store.lastOpen;
      this.savedBest = Number.isInteger(store.best) ? store.best : 0;
    } catch {
      /* Start fresh when the file is unreadable. */
    }
  }
  private async save() {
    const vacations = this.vacations.map(v => [formatStandardDate(v.start), formatStandardDate(v.end)]);
    try {
      await this.storage.write(
        'visits',
        JSON.stringify({
          userId: this.uid,
          lastOpen: this.lastOpen,
          best: this.savedBest,
          dates: [...this.dates],
          queue: [...this.queue],
          vacations,
        }),
      );
    } catch {
      /* Keep this run in memory. */
    }
  }
  private recompute(today: Date) {
    const dates: Date[] = [];
    for (const key of this.dates) {
      const date = tryParseStandardDate(key);
      if (!date || date < plusDays(today, -400)) this.dates.delete(key);
      else dates.push(date);
    }
    this.streak = computeVisitStreak(dates, today, this.vacations);
    return this.streak;
  }
  open() {
    return this.run(true);
  }
  refresh() {
    return this.run(false);
  }
  private run(open: boolean) {
    const date = this.today;
    this.pending = this.pending.then(async () => {
      this.ready ??= this.read();
      await this.ready;
      const key = formatStandardDate(date);
      const fresh = open && this.lastOpen !== key;
      if (fresh) {
        this.lastOpen = key;
        this.dates.add(key);
        this.queue.add(key);
        await this.save();
      }
      const streak = this.recompute(date);
      if (fresh && this.dates.size === 1 && !this.savedBest) this.waiting = true;
      else if (open && (fresh || !this.greeting)) this.greeting = new VisitGreeting(streak, false, false, !fresh);
      this.notify();
      await this.sync();
    });
    return this.pending;
  }
  private merge(res: VisitStreakRes) {
    const last = tryParseStandardDate(res.lastVisit);
    if (last) {
      this.dates.add(formatStandardDate(last));
      let added = 1;
      for (let i = 1; i <= 400 && added < res.current; i++) {
        const day = plusDays(last, -i);
        if (this.vacations.some(v => v.start <= day && day <= v.end)) continue;
        this.dates.add(formatStandardDate(day));
        added++;
      }
    }
    const previous = tryParseStandardDate(res.previousVisit);
    if (previous) this.dates.add(formatStandardDate(previous));
    this.savedBest = Math.max(this.savedBest, res.best);
  }
  private async sync() {
    const id = this.uid;
    if (!id || id !== this.session.userId) return;
    const away = await this.session.vacations.list(id);
    if (away.ok) {
      this.vacations = [];
      for (const v of away.value) {
        const start = tryParseStandardDate(v.startDate),
          end = tryParseStandardDate(v.endDate);
        if (start && end) this.vacations.push({ start, end });
      }
    }
    const queue = [...this.queue].sort((a, b) => Number(tryParseStandardDate(a)) - Number(tryParseStandardDate(b)));
    for (const key of queue) {
      if (id !== this.session.userId) return;
      const day = tryParseStandardDate(key);
      if (!day) continue;
      const res = await this.session.visits.record(id, day);
      if (res.ok) this.merge(res.value);
      else if (res.problem.status !== 400) {
        await this.save();
        if (this.streak && (this.waiting || (this.greeting && !this.greeting.first))) {
          this.waiting = false;
          this.greeting = new VisitGreeting(this.streak, false, true, this.greeting?.counted);
          this.notify();
        }
        return;
      }
      this.queue.delete(key);
    }
    if (!queue.length) {
      const res = await this.session.visits.streak(id);
      if (res.ok) this.merge(res.value);
    }
    await this.save();
    const streak = this.recompute(this.today);
    if (this.waiting || this.greeting) {
      const first = (this.waiting || !!this.greeting?.first) && this.savedBest <= 1 && !streak.previousVisit;
      this.greeting = new VisitGreeting(streak, first, false, this.greeting?.counted);
      this.waiting = false;
    }
    this.notify();
  }
}

const shared = new WeakMap<object, { generation: number; visits: VisitController }>();
/** Today, Me and the visit sheet share one count: what one waits for, the others wait for too. */
export function visitsOf(session: Session & Pick<SessionController, 'generation'>): VisitController {
  const { generation } = session;
  let known = shared.get(session);
  if (known?.generation !== generation) {
    known = { generation, visits: new VisitController(session) };
    shared.set(session, known);
  }
  return known.visits;
}
