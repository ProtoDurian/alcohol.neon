import type { PlanRes, VacationRes } from '../../api/zinc';
import { formatStandardDate, tryParseStandardDate } from '../../core/dateFormat';
import { Err, Ok, Problem } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import { Changes } from '../dashboard/changes';
import { dateOnly } from '../visit/visitStreak';

export function vacationStatusFor(v: VacationRes, now = new Date()): 'active' | 'upcoming' | 'ended' {
  const start = tryParseStandardDate(v.startDate),
    end = tryParseStandardDate(v.endDate),
    today = dateOnly(now);
  if (!start || today < start) return 'upcoming';
  return end && today > end ? 'ended' : 'active';
}
export const vacationsStartingIn = (rows: VacationRes[], year: number) =>
  rows.filter(v => tryParseStandardDate(v.startDate)?.getFullYear() === year).length;
function decorate(rows: VacationRes[]) {
  const rank = { active: 0, upcoming: 1, ended: 2 };
  return rows
    .map(res => ({ res, status: vacationStatusFor(res) }))
    .sort((a, b) => {
      const first = tryParseStandardDate(a.res.startDate),
        second = tryParseStandardDate(b.res.startDate);
      return rank[a.status] - rank[b.status] || (first && second ? first.getTime() - second.getTime() : 0);
    });
}
type Session = Pick<SessionController, 'userId' | 'vacations' | 'subscriptions'>;
export class VacationController extends Changes {
  phase: 'loading' | 'ready' | 'error' = 'loading';
  error: Problem | null = null;
  actionError: { problem: Problem; doing: string; retry: () => void } | null = null;
  items: ReturnType<typeof decorate> = [];
  private plans: PlanRes[] = [];
  private tier?: string | null;
  private uid: string | null;
  private request = 0;
  readonly busy = new Set<string>();
  constructor(private session: Session) {
    super();
    this.uid = session.userId;
  }
  get plan() {
    return this.plans.find(p => p.key?.toLowerCase() === this.tier?.toLowerCase());
  }
  get allowedThisYear() {
    return this.plan?.vacationWindowsYearly;
  }
  get usedThisYear() {
    return vacationsStartingIn(
      this.items.map(i => i.res),
      new Date().getFullYear(),
    );
  }
  get atLimit() {
    return this.allowedThisYear != null && this.usedThisYear >= this.allowedThisYear;
  }
  get maxDays() {
    const n = this.plan?.vacationMaxDays;
    return n && n > 0 ? n : null;
  }
  clearActionError() {
    this.actionError = null;
    this.notify();
  }
  async load() {
    const uid = this.uid;
    if (!uid) {
      this.error = Problem.local('Not signed in', { type: 'neon:auth', status: 401 });
      this.phase = 'error';
      this.notify();
      return;
    }
    const request = ++this.request;
    this.phase = 'loading';
    this.error = null;
    this.notify();
    const [rows, plans, tier] = await Promise.all([
      this.session.vacations.list(uid),
      this.plans.length ? new Ok(this.plans) : this.session.subscriptions.plans(),
      this.session.subscriptions.current(uid),
    ]);
    if (request !== this.request) return;
    if (plans.ok) this.plans = plans.value;
    if (tier.ok) this.tier = tier.value.tier;
    if (rows.ok) {
      this.items = decorate(rows.value);
      this.phase = 'ready';
    } else {
      this.error = rows.problem;
      this.phase = 'error';
    }
    this.notify();
  }
  private async refresh(uid: string) {
    const rows = await this.session.vacations.list(uid);
    if (rows.ok) this.items = decorate(rows.value);
    this.notify();
  }
  async change(id: string, endToday: boolean) {
    const uid = this.uid;
    if (!uid || this.busy.has(id)) return;
    this.busy.add(id);
    this.clearActionError();
    const result = await (endToday ? this.session.vacations.endToday(uid, id) : this.session.vacations.remove(uid, id));
    await this.refresh(uid);
    this.busy.delete(id);
    const item = this.items.find(i => i.res.id === id);
    const end = tryParseStandardDate(item?.res.endDate);
    if (!result.ok && result.problem.status !== 404 && item && (!endToday || !end || end > dateOnly(new Date()))) {
      this.actionError = {
        problem: result.problem,
        doing: endToday ? 'end the vacation' : 'delete the vacation',
        retry: () => this.change(id, endToday),
      };
    }
    this.notify();
  }
  async create(start: Date, end: Date, timezone: string) {
    const uid = this.uid;
    if (!uid) return new Err(Problem.unauthenticated);
    const req = { startDate: formatStandardDate(start), endDate: formatStandardDate(end), timezone };
    const result = await this.session.vacations.create(uid, req);
    if (result.ok || result.problem.noAnswer || result.problem.status >= 500) {
      await this.refresh(uid);
      if (!result.ok) {
        const match = this.items.find(i => i.res.startDate === req.startDate && i.res.endDate === req.endDate);
        if (match) return new Ok(match.res);
      }
    }
    return result;
  }
}
