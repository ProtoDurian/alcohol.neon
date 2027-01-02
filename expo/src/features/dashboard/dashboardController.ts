import type { HabitOverviewHabitRes as Habit, HabitOverviewResponse } from '../../api/zinc';
import { AppConfig } from '../../config/appConfig';
import { LaunchTimeline } from '../../core/launchTimeline';
import { Problem } from '../../core/problem';
import { isNoOpenDay, settledByOtherProof } from '../../data/execution';
import { LiveActivityService } from '../../services/liveActivityService';
import { NotificationService } from '../../services/notificationService';
import { WidgetService } from '../../services/widgetService';
import type { SessionController } from '../../session/controller';
import { Changes } from './changes';
import { buildTodayPlan, proofLabel, todayStateOf, userOrder } from './todayPlan';

type Session = Pick<
  SessionController,
  'userId' | 'generation' | 'takeOverviewPrefetch' | 'takeCachedOverview' | 'cachedOverviewStale' | 'syncDevice'
> & {
  auth: Pick<SessionController['auth'], 'zincAccessToken'>;
  habits: Pick<SessionController['habits'], 'overview' | 'reorder'>;
  executions: Pick<SessionController['executions'], 'complete' | 'skip' | 'undoComplete'>;
  cache: Pick<SessionController['cache'], 'saveOverview'>;
};
type Failure = { problem: Problem; doing: string; name?: string; retry?: () => Promise<void> };
type Action = 'skip' | 'tick' | 'undo';
export class DashboardController extends Changes {
  phase: 'loading' | 'ready' | 'error' = 'loading';
  error: Problem | null = null;
  refreshError: Problem | null = null;
  actionError: Failure | null = null;
  toast: Failure | null = null;
  undoOffer: { id: string; by: string | null } | null = null;
  overview: HabitOverviewResponse | null = null;
  stale = false;
  fromCache = false;
  private loadedAt = new Date();
  private request = 0;
  private busy = new Set<string>();
  private settled = new Map<string, { date?: string | null; status: string }>();
  private order?: string[];
  private waiting?: string[];
  private saving = false;
  private savedBefore = 0;
  private readonly generation: number;
  private readonly uid: string | null;
  private disposed = false;
  private canSync = false;
  constructor(
    private session: Session | null,
    fixture?: HabitOverviewResponse,
  ) {
    super();
    this.generation = session?.generation ?? 0;
    this.uid = session?.userId ?? null;
    this.overview = session ? session.takeCachedOverview() : (fixture ?? null);
    if (this.overview) {
      this.phase = 'ready';
      this.fromCache = !!session;
      this.stale = session?.cachedOverviewStale ?? false;
    }
  }
  dispose() {
    this.disposed = true;
  }
  setFixture(overview: HabitOverviewResponse) {
    if (this.session) return;
    this.overview = overview;
    this.notify();
  }
  startDeviceSync() {
    if (this.canSync || !this.current) return;
    this.canSync = true;
    if (this.overview && !this.fromCache) this.syncIntegrations();
  }
  private get current() {
    return !this.disposed && this.session?.generation === this.generation && this.uid === this.session.userId;
  }
  get habits() {
    return this.overview?.habits ?? [];
  }
  get totalSkip() {
    return this.overview?.totalSkip ?? 0;
  }
  get skipsLeft() {
    return Math.max(0, this.totalSkip - (this.overview?.usedSkip ?? 0));
  }
  get plan() {
    return buildTodayPlan(this.habits, this.loadedAt, this.todayStatus, this.order);
  }
  todayStatus = (h: Habit) => {
    const stored = this.settled.get(h.id ?? '');
    return stored && stored.date === h.status.today ? stored.status : h.status.todayStatus;
  };
  canUndo(h: Habit) {
    return !this.stale && !!h.canUndo && this.todayStatus(h) === 'succeeded';
  }
  isBusy(h: Habit) {
    return this.busy.has(h.id ?? '');
  }
  clearUndoOffer() {
    this.undoOffer = null;
    this.notify();
  }
  clearActionError() {
    this.actionError = null;
    this.notify();
  }
  takeToast() {
    const t = this.toast;
    this.toast = null;
    return t;
  }
  async load(quiet = false) {
    if (!this.current || !this.session) return;
    const uid = this.uid;
    if (!uid) {
      this.error = Problem.local('Not signed in', { type: 'neon:auth', status: 401 });
      this.phase = 'error';
      this.notify();
      return;
    }
    if (!quiet) this.phase = 'loading';
    this.error = null;
    const request = ++this.request;
    this.notify();
    const res = await (this.session.takeOverviewPrefetch() ?? this.session.habits.overview(uid));
    if (!this.current || request !== this.request) return;
    if (res.ok) {
      this.overview = res.value;
      if (!this.saving && !this.waiting && request > this.savedBefore) this.order = undefined;
      this.stale = false;
      this.fromCache = false;
      this.loadedAt = new Date();
      this.settled.clear();
      this.refreshError = null;
      this.phase = 'ready';
      void this.session.cache.saveOverview(uid, res.value);
      LaunchTimeline.mark('today-refreshed');
      if (this.canSync) this.syncIntegrations();
    } else if (this.overview) {
      this.refreshError = res.problem;
      this.phase = 'ready';
    } else {
      this.error = res.problem;
      this.phase = 'error';
    }
    this.notify();
  }
  private syncIntegrations() {
    this.syncReminders();
    this.syncSchedule();
  }
  private syncReminders() {
    if (!this.session) return;
    const service: NotificationService = NotificationService.instance;
    void this.session.syncDevice(this.generation, async () => {
      if (!this.current) return;
      await service.syncHabits(this.habits, { isCurrent: () => this.current, todayStatus: this.todayStatus });
    });
  }
  private syncSchedule() {
    const session = this.session;
    if (!session) return;
    const plan = this.plan;
    const widget: WidgetService = WidgetService.instance;
    const activity: LiveActivityService = LiveActivityService.instance;
    void session.syncDevice(this.generation, async () => {
      if (this.current) await activity.show(plan);
    });
    void session.syncDevice(this.generation, async () => {
      if (!this.current) return;
      const token = await session.auth.zincAccessToken();
      if (!this.current) return;
      await widget.sync(plan);
      if (this.current) await widget.cacheAuth({ baseUrl: AppConfig.current.zincBaseUrl, token, userId: this.uid });
    });
  }
  get canReorder() {
    return !!this.habits.length && this.habits.every(h => h.id != null && h.sortOrder != null);
  }
  reorder(ids: string[]) {
    const uid = this.uid;
    if (!uid || !this.current || !this.canReorder) return;
    const base = this.order ?? [...this.habits].sort(userOrder(this.habits)).map(h => h.id as string);
    const moving = new Set(ids);
    let i = 0;
    const full = base.map(id => (moving.has(id) ? ids[i++] : id));
    if (full.every((id, j) => id === base[j])) return;
    this.order = full;
    if (this.saving) this.waiting = full;
    else void this.saveOrder(uid, full);
    this.notify();
  }
  private async saveOrder(uid: string, order: string[]): Promise<void> {
    if (!this.session) return;
    this.saving = true;
    const res = await this.session.habits.reorder(uid, order);
    if (!this.current) return;
    this.saving = false;
    const waiting = this.waiting;
    this.waiting = undefined;
    if (res.ok) {
      if (waiting) return this.saveOrder(uid, waiting);
      this.savedBefore = this.request;
      await this.load(true);
    } else {
      this.order = undefined;
      this.toast = { problem: res.problem, doing: 'save the new order' };
      this.notify();
      if (res.problem.status === 400) await this.load(true);
    }
  }
  async act(h: Habit, action: Action) {
    const uid = this.uid,
      id = h.id,
      version = h.version.id;
    if (!this.session || !uid || !id || !version || !this.current || this.stale || this.busy.has(id)) return;
    const undo = action === 'undo',
      skip = action === 'skip';
    if (undo && !this.canUndo(h)) return;
    if (!undo && this.settled.has(id) && this.settled.get(id)?.status !== 'not_applicable') return;
    if (skip && !this.skipsLeft) return;
    this.busy.add(id);
    if (undo) this.undoOffer = null;
    this.clearActionError();
    const doing = `${action} ${h.name ?? 'this habit'}`;
    const find = () => this.habits.find(item => item.id === id);
    const retry = async () => {
      const current = find();
      if (current) await this.act(current, action);
    };
    const executions = this.session.executions;
    const res = await (undo
      ? executions.undoComplete(uid, version)
      : skip
        ? executions.skip(uid, version)
        : executions.complete(uid, version));
    if (!this.current) return;
    this.busy.delete(id);
    if (res.ok) {
      this.settled.set(id, { date: h.status.today, status: undo ? 'not_applicable' : skip ? 'skip' : 'succeeded' });
      this.notify();
      await this.load(true);
      if (!this.current) return;
      if (this.canSync && !undo && this.refreshError) this.syncReminders();
      const by = res.value && !skip ? settledByOtherProof(res.value) : null;
      const now = find();
      if (by != null) this.undoOffer = { id, by: proofLabel(h) ?? '' };
      else if (action === 'tick' && now && this.canUndo(now)) this.undoOffer = { id, by: null };
    } else {
      let problem = res.problem;
      const noDay = !undo && isNoOpenDay(problem);
      if (undo && problem.status === 409) {
        this.toast = { problem, doing };
        this.notify();
        await this.load(true);
        return;
      }
      if (noDay || problem.noAnswer || problem.status >= 500) {
        await this.load(true);
        if (!this.current) return;
        const now = find();
        if (
          !now ||
          (undo ? this.todayStatus(now) !== 'succeeded' : todayStateOf(now, this.todayStatus(now)) !== 'todo')
        )
          return;
        if (noDay)
          problem = Problem.local('Can’t tick this one right now. Try again soon.', {
            type: 'neon:busy',
            status: problem.status,
            data: problem.data,
            traceId: problem.traceId,
            request: problem.request,
            at: problem.at,
          });
      }
      this.actionError = { problem, doing, name: h.name ?? undefined, retry };
    }
    this.notify();
  }
}
