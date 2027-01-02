// fallow-ignore-file unused-class-member
import { ApiClient } from '../api/client';
import type { ConfigurationPrincipalRes, HabitOverviewResponse, PaymentConsentRes } from '../api/zinc';
import type { Auth } from '../auth/session';
import { AppConfig } from '../config/appConfig';
import { LaunchTimeline } from '../core/launchTimeline';
import { Err, Ok, Problem, type Result } from '../core/problem';
import { repositories } from '../data/repositories';
import { SessionCache } from './cache';
import { deviceTimezone, shouldSyncTimezone, TimezonePreference, timezoneSettledMessage } from './timezone';

// fallow-ignore-next-line unused-type
export type SessionPhase = 'idle' | 'bootstrapping' | 'ready' | 'error';
type DeviceAction = () => Promise<void>;
type Options = {
  cache?: SessionCache;
  timezonePreference?: TimezonePreference;
  timezone?: typeof deviceTimezone;
  api?: ApiClient;
};

export class SessionController {
  readonly api: ApiClient;
  readonly cache: SessionCache;
  readonly timezonePreference: TimezonePreference;
  private readonly timezone: typeof deviceTimezone;
  private readonly repos;
  get users() {
    return this.repos.users;
  }
  get configs() {
    return this.repos.configs;
  }
  get charities() {
    return this.repos.charities;
  }
  get causes() {
    return this.repos.causes;
  }
  get habits() {
    return this.repos.habits;
  }
  get executions() {
    return this.repos.executions;
  }
  get payments() {
    return this.repos.payments;
  }
  get protections() {
    return this.repos.protections;
  }
  get vacations() {
    return this.repos.vacations;
  }
  get subscriptions() {
    return this.repos.subscriptions;
  }
  get nfcTags() {
    return this.repos.nfcTags;
  }
  get friends() {
    return this.repos.friends;
  }
  get friendStakes() {
    return this.repos.friendStakes;
  }
  get inbox() {
    return this.repos.inbox;
  }
  get proofs() {
    return this.repos.proofs;
  }
  get devices() {
    return this.repos.devices;
  }
  get visits() {
    return this.repos.visits;
  }
  get penalties() {
    return this.repos.penalties;
  }
  get strava() {
    return this.repos.strava;
  }

  private listeners = new Set<() => void>();
  private cleanups = new Set<DeviceAction>();
  private deviceWork = Promise.resolve();
  private shown = false;
  private consentPending = false;
  private timezoneSync?: Promise<boolean>;
  private timezoneNotice: string | null = null;
  private cachedOverview: HabitOverviewResponse | null = null;
  private overviewPrefetch: Promise<Result<HabitOverviewResponse>> | null = null;
  private revision = 0;
  private unsubscribe?: () => void;
  generation = 0;
  phase: SessionPhase = 'idle';
  error: Problem | null = null;
  userId: string | null = null;
  config: ConfigurationPrincipalRes | null = null;
  consent: PaymentConsentRes | null = null;
  followPhoneTimezone = true;
  cachedOverviewStale = false;
  get hasPaymentConsent() {
    return this.consent?.hasPaymentConsent ?? false;
  }

  constructor(
    readonly auth: Auth,
    options: Options = {},
  ) {
    this.api =
      options.api ??
      new ApiClient(
        AppConfig.current.zincBaseUrl,
        () => auth.zincAccessToken(),
        refused => auth.zincAccessToken(refused),
      );
    this.cache = options.cache ?? new SessionCache();
    this.timezonePreference = options.timezonePreference ?? new TimezonePreference();
    this.timezone = options.timezone ?? deviceTimezone;
    this.repos = repositories(this.api);
  }
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  snapshot = () => this.revision;
  private notify() {
    this.revision++;
    for (const listener of this.listeners) listener();
  }
  start() {
    if (this.unsubscribe) return;
    this.unsubscribe = this.auth.subscribe(state => {
      if (state.status === 'signedIn') {
        if (this.phase === 'idle') void this.bootstrap();
      } else if (this.phase !== 'idle') {
        this.reset();
        for (const action of this.cleanups) this.enqueue(action);
        void this.cache.clear();
        this.notify();
      }
    });
    if (this.auth.status === 'signedIn' && this.phase === 'idle') void this.bootstrap();
  }
  dispose() {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.generation++;
    if (this.phase === 'bootstrapping') this.phase = 'idle';
  }
  get todayShown() {
    return this.shown;
  }
  markTodayShown() {
    if (this.shown || this.phase !== 'ready') return;
    this.shown = true;
    this.notify();
    this.loadPendingConsent();
  }
  private loadPendingConsent() {
    if (!this.shown || !this.consentPending) return;
    this.consentPending = false;
    void this.refreshConsent();
  }
  registerDeviceCleanup(action: DeviceAction) {
    this.cleanups.add(action);
    return () => {
      this.cleanups.delete(action);
    };
  }
  private enqueue(action: DeviceAction) {
    this.deviceWork = this.deviceWork.then(action).catch(() => {
      console.info('Could not sync optional device integrations.');
    });
    return this.deviceWork;
  }
  syncDevice(generation: number, action: DeviceAction) {
    return this.enqueue(async () => {
      if (generation === this.generation && this.auth.status === 'signedIn') await action();
    });
  }
  private reset() {
    this.generation++;
    this.phase = 'idle';
    this.userId = null;
    this.config = null;
    this.error = null;
    this.consent = null;
    this.shown = false;
    this.consentPending = false;
    this.timezoneNotice = null;
    this.timezoneSync = undefined;
    this.cachedOverview = null;
    this.cachedOverviewStale = false;
    this.overviewPrefetch = null;
  }
  takeCachedOverview() {
    const value = this.cachedOverview;
    this.cachedOverview = null;
    return value;
  }
  takeOverviewPrefetch() {
    const value = this.overviewPrefetch;
    this.overviewPrefetch = null;
    return value;
  }
  takeTimezoneNotice() {
    const value = this.timezoneNotice;
    this.timezoneNotice = null;
    return value;
  }
  private fail(problem: Problem) {
    this.phase = 'error';
    this.error = problem;
    this.notify();
  }
  async bootstrap() {
    this.reset();
    const generation = this.generation;
    this.phase = 'bootstrapping';
    const uid = this.auth.claims()?.sub ?? null;
    this.userId = uid;
    this.notify();
    if (!uid) return this.fail(Problem.unauthenticated);
    LaunchTimeline.mark('bootstrap-claims');
    const snapshot = await this.cache.load(uid);
    if (generation !== this.generation) return;
    if (snapshot) {
      this.config = snapshot.config;
      this.cachedOverview = snapshot.overview;
      this.cachedOverviewStale = snapshot.savedAt.toDateString() !== new Date().toDateString();
      this.phase = 'ready';
      LaunchTimeline.mark('bootstrap-cached');
      this.notify();
    }
    let accessToken: string | null;
    try {
      accessToken = await this.auth.zincAccessToken();
    } catch (error) {
      if (generation === this.generation) this.fail(Problem.network(error));
      return;
    }
    if (generation !== this.generation) return;
    const idToken = this.auth.idToken();
    LaunchTimeline.mark('bootstrap-tokens');
    if (!accessToken || !idToken)
      return this.fail(
        Problem.local('Could not read sign-in tokens', {
          type: 'neon:auth',
          detail: 'No id/access token available after sign-in. Try signing in again.',
        }),
      );
    if (!snapshot) this.overviewPrefetch = this.habits.overview(uid);
    const meRequest = this.users.me();
    let configRequest = this.configs.mine();
    const followRequest = this.timezonePreference.loadFollowPhone();
    const me = await meRequest;
    if (generation !== this.generation) return;
    if (!me.ok) {
      if (me.problem.status !== 404) return this.fail(me.problem);
      const created = await this.users.create({ idToken, accessToken });
      if (generation !== this.generation) return;
      if (!created.ok && created.problem.status !== 409 && !created.problem.title.toLowerCase().includes('conflict'))
        return this.fail(created.problem);
      this.overviewPrefetch = null;
      configRequest = this.configs.mine();
    }
    const follow = await followRequest;
    const config = await configRequest;
    if (generation !== this.generation) return;
    this.followPhoneTimezone = follow;
    if (config.ok) {
      this.config = config.value.principal;
      if ((await this.syncDeviceTimezone()) && generation === this.generation) this.overviewPrefetch = null;
    } else if (config.problem.status === 404) {
      this.overviewPrefetch = null;
      const timezone = (await this.timezone()) ?? 'UTC';
      if (generation !== this.generation) return;
      const created = await this.configs.create({ timezone });
      if (generation !== this.generation) return;
      if (created.ok) this.config = created.value;
      else if (created.problem.status === 409) {
        const reread = await this.configs.mine();
        if (generation !== this.generation) return;
        if (!reread.ok) return this.fail(reread.problem);
        this.config = reread.value.principal;
        await this.syncDeviceTimezone();
      } else return this.fail(created.problem);
    } else {
      this.overviewPrefetch = null;
      return this.fail(config.problem);
    }
    if (generation !== this.generation) return;
    this.consentPending = true;
    this.loadPendingConsent();
    if (this.config) void this.cache.saveConfig(uid, this.config);
    LaunchTimeline.mark('bootstrap-ready');
    this.phase = 'ready';
    this.notify();
  }
  async refreshConsent() {
    const uid = this.userId;
    const generation = this.generation;
    if (!uid) return new Err(Problem.unauthenticated);
    this.consentPending = false;
    const result = await this.payments.consent(uid);
    if (generation !== this.generation) return new Err(Problem.unauthenticated);
    if (result.ok) {
      this.consent = result.value;
      this.notify();
    }
    return result;
  }
  private changeConfig(config: ConfigurationPrincipalRes) {
    this.config = config;
    if (this.userId) void this.cache.saveConfig(this.userId, config);
    this.notify();
  }
  async rememberCharity(charityId: string) {
    const generation = this.generation;
    const cfg = this.config;
    if (!cfg?.id || cfg.defaultCharityId === charityId) return;
    const result = await this.configs.update(cfg.id, { timezone: cfg.timezone, defaultCharityId: charityId });
    if (result.ok && generation === this.generation) this.changeConfig(result.value.principal);
  }
  async refreshConfig() {
    const generation = this.generation;
    const result = await this.configs.mine();
    if (generation !== this.generation) return new Err(Problem.unauthenticated);
    if (!result.ok) return result;
    this.changeConfig(result.value.principal);
    return new Ok(result.value.principal);
  }
  syncDeviceTimezone() {
    if (this.timezoneSync) return this.timezoneSync;
    const sync = this.syncTimezone().finally(() => {
      if (this.timezoneSync === sync) this.timezoneSync = undefined;
    });
    this.timezoneSync = sync;
    return sync;
  }
  private async syncTimezone() {
    const generation = this.generation;
    const cfg = this.config;
    if (!cfg?.id || !this.followPhoneTimezone) return false;
    const device = await this.timezone();
    if (
      generation !== this.generation ||
      !device ||
      !shouldSyncTimezone({
        followPhone: this.followPhoneTimezone,
        deviceTimezone: device,
        configuredTimezone: cfg.timezone,
      })
    )
      return false;
    const result = await this.configs.update(cfg.id, { timezone: device, defaultCharityId: cfg.defaultCharityId });
    if (!result.ok || generation !== this.generation) return false;
    this.timezoneNotice = timezoneSettledMessage(device, result.value.settledChecks) ?? this.timezoneNotice;
    this.changeConfig(result.value.principal);
    return true;
  }
  async setFollowPhoneTimezone(follow: boolean) {
    try {
      await this.timezonePreference.saveFollowPhone(follow);
    } catch (error) {
      return new Err(
        Problem.local('Could not save the timezone preference', { type: 'neon:storage', detail: String(error) }),
      );
    }
    this.followPhoneTimezone = follow;
    this.notify();
    if (follow) await this.syncDeviceTimezone();
    return new Ok(undefined);
  }
}
