import { decodeCircleProgressRes, decodePerfectWeekRes, type PlanRes, type ProtectionBalanceRes } from '../../api/zinc';
import { Ok, type Problem } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import { vacationStatusFor } from '../vacation/vacationController';
import { Changes } from './changes';
import { type CircleMember, circleMember, type PerfectWeek, perfectWeek } from './circleWeek';
import type { TodayPlan } from './todayPlan';

export class Summary extends Changes {
  friends: CircleMember[] | null = null;
  week: PerfectWeek | null = null;
  circleLoaded = false;
  balance: ProtectionBalanceRes | null = null;
  vacationOn: boolean | null = null;
  loading = false;
  error: Problem | null = null;
  plans: PlanRes[] = [];
  private tier?: string | null;
  private circleRequest = 0;
  private balanceRequest = 0;
  constructor(
    private session: SessionController | null,
    fixture?: Pick<Summary, 'week' | 'friends'>,
  ) {
    super();
    if (!session && fixture) {
      this.circleLoaded = true;
      this.week = fixture.week;
      this.friends = fixture.friends;
    }
  }
  get plan() {
    return this.plans.find(p => p.key?.toLowerCase() === this.tier?.toLowerCase());
  }
  async circle() {
    if (!this.session) return;
    const uid = this.session.userId;
    if (!uid) return;
    const request = ++this.circleRequest;
    const [friends, week] = await Promise.all([
      this.session.api.get(`/api/v1.0/Friend/${uid}/today`, json => {
        if (!Array.isArray(json)) throw new Error('Expected a list');
        return json
          .map(decodeCircleProgressRes)
          .filter(r => !r.isSelf && r.userId !== uid)
          .map(circleMember);
      }),
      this.session.api.get(`/api/v1.0/Protection/${uid}/perfect-week`, json => perfectWeek(decodePerfectWeekRes(json))),
    ]);
    if (request !== this.circleRequest) return;
    if (friends.ok) this.friends = friends.value;
    if (week.ok) this.week = week.value;
    this.circleLoaded = true;
    this.notify();
  }
  async load() {
    if (!this.session) return;
    const uid = this.session.userId;
    if (!uid) return;
    const request = ++this.balanceRequest;
    this.loading = true;
    this.error = null;
    this.notify();
    const [balance, vacations, plans, sub] = await Promise.all([
      this.session.protections.balance(uid),
      this.session.vacations.list(uid),
      this.plans.length ? new Ok(this.plans) : this.session.subscriptions.plans(),
      this.session.subscriptions.current(uid),
    ]);
    if (request !== this.balanceRequest) return;
    if (balance.ok) this.balance = balance.value;
    else this.error = balance.problem;
    if (vacations.ok) this.vacationOn = vacations.value.some(v => vacationStatusFor(v) === 'active');
    if (plans.ok) this.plans = plans.value;
    if (sub.ok) this.tier = sub.value.tier;
    this.loading = false;
    this.notify();
  }
  finishesWeek(plan: TodayPlan) {
    const w = this.week;
    if (
      !w ||
      w.days.includes('notPerfect') ||
      w.days.slice(w.today + 1).includes('pending') ||
      !['pending', 'perfect'].includes(w.days[w.today]) ||
      plan.items.some(i => i.state === 'skipped' || i.state === 'frozen')
    )
      return null;
    const now = new Date();
    return w.start ?? new Date(now.getFullYear(), now.getMonth(), now.getDate() - w.today).toISOString();
  }
}
