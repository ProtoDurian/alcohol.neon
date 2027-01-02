import { useEffect, useMemo, useReducer } from 'react';
import type { DowngradePreviewRes, PlanRes, SubscriptionCtaRes, SubscriptionRes } from '../../api/zinc';
import { AppConfig } from '../../config/appConfig';
import { Err, Problem } from '../../core/problem';
import type { ProtectionRepository, SubscriptionRepository } from '../../data/contracts';
import { describeStoreError, RevenueCatBilling, type StoreBilling, type StorePrice } from '../../services/storeBilling';
import type { StorefrontInfo, StorefrontService } from '../../services/storefrontService';
import { StoreStorefrontService } from '../../services/storefrontService';
import type { SessionController } from '../../session/controller';
import { BillingNoticeMemory } from './billingNotices';
import { BillingActions, BillingStatus } from './billingStatus';

type SubscriptionCtaVariant = 'web' | 'store' | 'manage' | 'neutral';
export type BillingEnd =
  | 'confirmed'
  | 'checking'
  | 'cancelled'
  | 'pending'
  | 'failed'
  | 'unsure'
  | 'otherAccount'
  | 'priceChanged'
  | 'conflict'
  | 'webOpened'
  | 'nothingFound'
  | 'noOwner'
  | 'checkFailed'
  | 'unavailable';
type Options = {
  repository: SubscriptionRepository;
  session?: Pick<SessionController, 'generation' | 'userId' | 'subscribe'>;
  storefront: StorefrontService;
  userId: string;
  store?: StoreBilling;
  protections?: ProtectionRepository;
  launcher?: (url: string) => Promise<boolean>;
  ios?: boolean;
  confirmDelay?: number;
  showStoreErrors?: () => boolean;
};
async function launch(url: string) {
  try {
    await (await import('react-native')).Linking.openURL(url);
    return true;
  } catch {
    return false;
  }
}
function secureUrl(value?: string | null) {
  if (!value || !/^https:\/\//i.test(value)) return null;
  try {
    return new URL(value).protocol === 'https:' ? value : null;
  } catch {
    return null;
  }
}
function planKey(res: SubscriptionRes | null) {
  if (!res) return null;
  const { checkedAt, ...plan } = res;
  return JSON.stringify(plan);
}
const rank = (tier?: string | null) => ['free', 'pro', 'ultimate'].indexOf(tier ?? 'free');

export class SubscriptionController {
  private lastKnown: BillingStatus | null = null;
  readonly memory: BillingNoticeMemory;
  readonly today = { checked: false, showing: false, hintChecked: false, hint: null as 'upgrade' | 'thanks' | null };
  private unsubscribe?: () => void;
  private readonly generation: number | undefined;
  private readonly listeners = new Set<() => void>();
  private readonly repo: SubscriptionRepository;
  private readonly userId: string;
  private readonly store?: StoreBilling;
  private readonly launcher: (url: string) => Promise<boolean>;
  private readonly confirmDelay: number;
  private cta: SubscriptionCtaRes | null = null;
  private statusRes: SubscriptionRes | null = null;
  private storefrontInfo: StorefrontInfo | null = null;
  private prices = new Map<string, StorePrice>();
  private disposed = false;
  loading = true;
  error: Problem | null = null;
  offline = false;
  status: BillingStatus | null = null;
  plans: PlanRes[] = [];
  pricesError: string | null = null;
  pricesLoaded = false;
  busy = false;
  opening = false;
  openError: Problem | null = null;
  manageFailed = false;
  recovered = false;
  preview: DowngradePreviewRes | null = null;
  restoredWasActive = false;
  constructor(private readonly options: Options) {
    this.repo = options.repository;
    this.memory = new BillingNoticeMemory({ user: options.userId });
    this.generation = options.session?.generation;
    this.unsubscribe = options.session?.subscribe(() => {
      if (!this.current) this.dispose();
    });
    this.userId = options.userId;
    this.store = options.store;
    this.launcher = options.launcher ?? launch;
    this.confirmDelay = options.confirmDelay ?? 2000;
  }
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  get current() {
    const session = this.options.session;
    return !this.disposed && (!session || (session.userId === this.userId && session.generation === this.generation));
  }
  dispose() {
    if (this.disposed) return;
    this.disposed = true;
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    if (this.options.session && activeControllers.get(this.options.session) === this)
      activeControllers.delete(this.options.session);
    this.lastKnown = this.status = null;
    this.cta = this.statusRes = this.preview = this.storefrontInfo = null;
    this.prices.clear();
    this.plans = [];
    this.openError = this.error = null;
    this.pricesError = null;
    this.recovered = this.restoredWasActive = this.offline = this.pricesLoaded = this.busy = false;
    this.today.checked = this.today.showing = this.today.hintChecked = false;
    this.today.hint = null;
    this.memory.forget(true);
    if (this.store instanceof RevenueCatBilling) this.store.forget();
    for (const listener of this.listeners) listener();
    this.listeners.clear();
  }
  private notify() {
    if (!this.disposed) for (const listener of this.listeners) listener();
  }
  get showStoreErrors() {
    return this.options.showStoreErrors?.() ?? false;
  }
  get tier() {
    return this.status?.tier ?? this.cta?.tier ?? null;
  }
  get ios() {
    return this.options.ios ?? this.storefrontInfo?.platform === 'ios';
  }
  get company() {
    switch (this.status?.source) {
      case 'apple':
        return 'Apple';
      case 'google':
        return 'Google Play';
      default:
        return this.ios ? 'Apple' : 'Google Play';
    }
  }
  get storeName() {
    return this.company === 'Apple' ? 'the App Store' : 'Google Play';
  }
  get actions(): BillingActions {
    return this.cta ? BillingActions.fromCta(this.cta) : new BillingActions();
  }
  get variant(): SubscriptionCtaVariant {
    switch (this.cta?.variant) {
      case 'web':
      case 'subscribe':
        return 'web';
      case 'store':
        return 'store';
      case 'manage':
        return 'manage';
      default:
        return 'neutral';
    }
  }
  get paidPlans() {
    return this.plans.filter(p => p.priceCents > 0).sort((a, b) => a.priceCents - b.priceCents);
  }
  planFor(tier?: string | null) {
    return this.plans.find(p => p.key?.toLowerCase() === tier?.toLowerCase()) ?? null;
  }
  get plan(): PlanRes | null {
    return this.planFor(this.tier);
  }
  get nextPlan() {
    const sorted = [...this.plans].sort((a, b) => a.priceCents - b.priceCents);
    const index = sorted.findIndex(p => p.key?.toLowerCase() === this.tier);
    return index < 0 ? null : (sorted[index + 1] ?? null);
  }
  priceOf(plan: PlanRes) {
    if (this.actions.checkoutWeb && !this.actions.checkoutStore) return SubscriptionController.webPrice(plan);
    return plan.storeProductId == null ? null : (this.prices.get(plan.storeProductId)?.text ?? null);
  }
  static webPrice(plan: PlanRes) {
    const currency = (plan.currency ?? 'USD').toUpperCase();
    return (currency === 'USD' ? 'US$' : `${currency} `) + (plan.priceCents / 100).toFixed(2);
  }
  clearOpenError() {
    this.openError = null;
    this.notify();
  }
  async load() {
    if (!this.current) return;
    this.loading = this.status == null && !this.offline;
    this.error = null;
    this.notify();
    const [plans, current, cta] = await Promise.all([
      this.plans.length ? null : this.repo.plans(),
      this.repo.current(this.userId),
      this.fetchCta(),
    ]);
    if (!this.current) return;
    if (plans?.ok) this.plans = plans.value;
    if (current.ok) {
      this.setStatus(current.value);
      this.offline = false;
    } else if (current.problem.noAnswer && this.lastKnown) {
      this.status = this.lastKnown;
      this.offline = true;
    } else this.error = current.problem;
    if (cta.ok) this.cta = cta.value;
    else if (!this.offline) this.error ??= cta.problem;
    this.loading = false;
    this.notify();
    await Promise.all([
      this.loadPreview(),
      this.actions.checkoutStore || this.actions.changePlan ? this.loadPrices() : null,
    ]);
  }
  private async fetchCta(known?: StorefrontInfo | null) {
    const info = known ?? (await this.options.storefront.resolve());
    if (!this.current) return new Err(Problem.unauthenticated);
    this.storefrontInfo = info;
    return this.repo.cta(this.userId, { platform: info.platform, storefront: info.countryCode });
  }
  private async applyStatus(res: SubscriptionRes) {
    // Publish the updated actions together with the confirmed plan.
    if (!this.current) return;
    if (this.cta && planKey(res) !== planKey(this.statusRes)) {
      const cta = await this.fetchCta(this.storefrontInfo);
      if (!this.current) return;
      if (cta.ok) this.cta = cta.value;
    }
    this.setStatus(res);
    this.notify();
  }
  async loadStatus() {
    if (!this.current) return;
    const current = await this.repo.current(this.userId);
    if (!this.current) return;
    if (current.ok) {
      this.setStatus(current.value);
      if (!this.plans.length) {
        const plans = await this.repo.plans();
        if (this.current && plans.ok) this.plans = plans.value;
      }
      await this.loadPreview();
    }
    this.loading = false;
    this.notify();
  }
  private setStatus(res: SubscriptionRes) {
    this.statusRes = res;
    const before = this.lastKnown?.state;
    this.status = BillingStatus.from(res);
    if (this.status.state === 'active' && (before === 'grace' || before === 'retrying')) this.recovered = true;
    this.lastKnown = this.status;
  }
  get comingTier() {
    const status = this.status;
    if (!status?.hasAccess) return null;
    if (status.downgradeBooked) return status.nextTier;
    return !status.autoRenew || status.pauseAt ? 'free' : null;
  }
  get habitsOver() {
    const max = this.preview?.habitsMax;
    return max == null ? 0 : Math.max(0, (this.preview?.habits?.length ?? 0) - max);
  }
  async loadPreview() {
    if (!this.current) return;
    const tier = this.comingTier;
    if (!tier) {
      this.preview = null;
      return;
    }
    const preview = await this.repo.downgradePreview(this.userId, tier);
    if (this.current && preview.ok) {
      this.preview = preview.value;
      this.notify();
    }
  }
  async previewFor(tier: string) {
    if (!this.current) return null;
    const preview = await this.repo.downgradePreview(this.userId, tier);
    return this.current && preview.ok ? preview.value : null;
  }
  async freezesHeld() {
    if (!this.current) return null;
    const result = await this.options.protections?.balance(this.userId);
    return this.current && result?.ok ? result.value.balance : null;
  }
  async keepHabits(ids: string[]) {
    if (!this.current) return Problem.unauthenticated;
    const result = await this.repo.keepHabits(this.userId, ids);
    if (!result.ok) return result.problem;
    await this.loadPreview();
    return null;
  }
  async loadPrices() {
    const store = this.store;
    this.pricesError = null;
    if (!this.current) return;
    if (!store || !(await store.signIn(this.userId, () => this.current))) {
      if (!this.current) return;
      this.pricesError = store?.lastError ?? 'This phone has no store.';
    } else {
      const wanted = this.paidPlans.flatMap(p =>
        p.storeProductId == null ? [] : [{ productId: p.storeProductId, basePlanId: p.storeBasePlanId }],
      );
      try {
        const prices = await store.prices(wanted);
        if (!this.current) return;
        this.prices = prices;
        const missing = wanted.filter(p => !this.prices.has(p.productId)).map(p => p.productId);
        if (missing.length) this.pricesError = `The store has no ${missing.join(' or ')}.`;
      } catch (error) {
        if (!this.current) return;
        this.prices.clear();
        this.pricesError = `Store prices: ${describeStoreError(error)}`;
      }
    }
    if (!this.current) return;
    this.pricesLoaded = true;
    this.notify();
  }
  buy(tier: string, options: { shownPrice?: string | null } = {}) {
    return this.run(() => this.checkout(tier, options.shownPrice, false));
  }
  changePlan(tier: string, options: { shownPrice?: string | null } = {}) {
    return this.run(() => this.checkout(tier, options.shownPrice, true));
  }
  private async run(action: () => Promise<BillingEnd>): Promise<BillingEnd> {
    if (!this.current) return 'unavailable';
    if (this.busy) return 'checking';
    this.busy = true;
    this.notify();
    try {
      return await action();
    } finally {
      this.busy = false;
      this.notify();
    }
  }
  private async checkout(tier: string, shownPrice: string | null | undefined, change: boolean): Promise<BillingEnd> {
    const info = this.storefrontInfo ?? (await this.options.storefront.resolve());
    if (!this.current) return 'unavailable';
    const result = await this.repo.checkout(this.userId, {
      tier,
      platform: info.platform,
      storefront: info.countryCode,
    });
    if (!result.ok) {
      const problem = result.problem;
      if (problem.code === 'billing_source_conflict') return 'conflict';
      if (problem.status === 503) return 'unavailable';
      return problem.noAnswer ? 'checkFailed' : 'failed';
    }
    if (!this.current) return 'unavailable';
    const checkout = result.value;
    if (checkout.route === 'web') {
      const url = secureUrl(checkout.handoffUrl);
      return url && (await this.launcher(url)) ? 'webOpened' : 'failed';
    }
    const store = this.store;
    const productId = checkout.storeProductId;
    if (!store || productId == null || !(await store.signIn(this.userId, () => this.current))) return 'unavailable';
    if (!this.current) return 'unavailable';
    const synced = await store.sync();
    if (!this.current) return 'unavailable';
    if (synced.outcome === 'otherAccount') return 'otherAccount';
    if (!change && synced.entitlements.has(tier)) return this.confirm(tier);
    const basePlanId = checkout.storeBasePlanId;
    if (shownPrice != null) {
      let prices: Map<string, StorePrice>;
      try {
        prices = await store.prices([{ productId, basePlanId }]);
      } catch (error) {
        if (!this.current) return 'unavailable';
        this.pricesError = `Store prices: ${describeStoreError(error)}`;
        return 'failed';
      }
      if (!this.current) return 'unavailable';
      const fresh = prices.get(productId);
      if (fresh && fresh.text !== shownPrice) {
        this.prices.set(productId, fresh);
        await this.repo.updateCheckout(this.userId, checkout.attemptId, 'closed');
        return 'priceChanged';
      }
    }
    const replacing = change ? this.planFor(this.status?.planTier)?.storeProductId : null;
    const deferred = change && rank(tier) < rank(this.status?.planTier);
    const bought = await store.buy(productId, { basePlanId, replacing, deferred, current: () => this.current });
    if (!this.current) return 'unavailable';
    switch (bought.outcome) {
      case 'purchased':
        return this.confirm(tier, deferred);
      case 'cancelled':
        await this.repo.updateCheckout(this.userId, checkout.attemptId, 'closed');
        return this.ios && (await this.confirmOnce(tier, deferred)) ? 'confirmed' : 'cancelled';
      case 'pending': {
        const pending = await this.repo.updateCheckout(this.userId, checkout.attemptId, 'pending');
        if (pending.ok) await this.applyStatus(pending.value);
        return 'pending';
      }
      case 'failed':
        await this.repo.updateCheckout(this.userId, checkout.attemptId, 'closed');
        return 'failed';
      default:
        return bought.outcome;
    }
  }
  private async confirm(tier: string, booked = false): Promise<BillingEnd> {
    for (let i = 0; i < 4; i++) {
      if (!this.current) return 'unavailable';
      if (await this.confirmOnce(tier, booked)) return 'confirmed';
      if (i < 3) await new Promise(resolve => setTimeout(resolve, this.confirmDelay));
    }
    return 'checking';
  }
  private async confirmOnce(tier: string, booked: boolean) {
    if (!this.current) return false;
    const result = await this.repo.sync(this.userId);
    if (!this.current || !result.ok) return false;
    await this.applyStatus(result.value);
    return booked ? this.status?.nextTier === tier : this.status?.tier === tier && this.status.hasAccess;
  }
  async checkStatus(tier?: string) {
    if (!this.current) return false;
    const result = await this.repo.sync(this.userId);
    if (!this.current) return false;
    if (result.ok) await this.applyStatus(result.value);
    else await this.load();
    return !!this.status?.paid && (!tier || this.status.tier === tier || this.status.nextTier === tier);
  }
  restore() {
    return this.run(async () => {
      const was = this.status?.paid ?? false;
      if (this.store && (await this.store.signIn(this.userId, () => this.current))) {
        if (!this.current) return 'unavailable';
        const result = await this.store.restore();
        if (!this.current) return 'unavailable';
        switch (result.outcome) {
          case 'otherAccount':
            return 'otherAccount';
          case 'unsure':
          case 'failed':
          case 'unavailable':
            return 'checkFailed';
        }
      }
      if (!this.current) return 'unavailable';
      const result = await this.repo.sync(this.userId);
      if (!this.current || !result.ok) return 'checkFailed';
      await this.applyStatus(result.value);
      if (!this.current) return 'unavailable';
      if (this.status?.supportRequired) return 'noOwner';
      this.restoredWasActive = was;
      return this.status?.paid ? 'confirmed' : 'nothingFound';
    });
  }
  async manageStore() {
    if (!this.current) return;
    this.manageFailed = false;
    const url = await this.store?.manageUrl();
    if (!this.current) return;
    this.manageFailed = !url || !(await this.launcher(url));
    this.notify();
  }
  async cancelWeb() {
    if (!this.current) return Problem.unauthenticated;
    this.busy = true;
    this.notify();
    const result = await this.repo.cancel(this.userId);
    if (!this.current) return Problem.unauthenticated;
    if (result.ok) await this.applyStatus(result.value);
    this.busy = false;
    this.notify();
    return result.ok ? null : result.problem;
  }
  async openPortal() {
    if (!this.current) return;
    const info = this.storefrontInfo ?? (await this.options.storefront.resolve());
    if (!this.current) return;
    this.opening = true;
    this.openError = null;
    this.notify();
    const result = await this.repo.webHandoff({ platform: info.platform, storefront: info.countryCode });
    if (!this.current) return;
    if (!result.ok) this.openError = result.problem;
    else {
      const url = secureUrl(result.value.url);
      if (!url)
        this.openError = Problem.local('Could not open the billing portal', {
          type: 'neon:handoff',
          detail: 'The server returned an unusable portal link.',
        });
      else if (!(await this.launcher(url)))
        this.openError = Problem.local('Could not open the browser', {
          type: 'neon:handoff',
          detail: 'No browser was available to open the billing portal.',
        });
    }
    this.opening = false;
    this.notify();
  }
}

const storeSessions = new WeakSet<SessionController>();
export function subscriptionControllerFor(session: SessionController) {
  if (!session.userId) return null;
  const userId = session.userId;
  if (!storeSessions.has(session)) {
    const generation = session.generation;
    const stop = session.subscribe(() => {
      if (session.generation === generation && session.userId === userId) return;
      stop();
      storeSessions.delete(session);
      void RevenueCatBilling.signOut(userId);
    });
    storeSessions.add(session);
  }
  return new SubscriptionController({
    session,
    repository: session.subscriptions,
    storefront: new StoreStorefrontService(),
    store: new RevenueCatBilling(),
    userId: session.userId,
    protections: session.protections,
    showStoreErrors: () => AppConfig.current.landscape === 'pichu',
    ios: (require('react-native') as typeof import('react-native')).Platform.OS === 'ios',
  });
}
// Today can unmount its hint, and the upgrade sheet closes before the picker mounts.
const activeControllers = new WeakMap<
  Pick<SessionController, 'userId' | 'subscribe' | 'generation'>,
  SubscriptionController
>();
function activeController(session: SessionController) {
  const existing = activeControllers.get(session);
  if (existing?.current) return existing;
  existing?.dispose();
  const controller = subscriptionControllerFor(session);
  if (controller) activeControllers.set(session, controller);
  return controller;
}
export function useSubscriptionController(injected?: SubscriptionController | null) {
  const { useSession } = require('../../session/hooks') as typeof import('../../session/hooks');
  const session = useSession();
  const controller: SubscriptionController | null = useMemo(
    () => injected ?? activeController(session),
    [injected, session, session.userId, session.generation],
  );
  const [, redraw] = useReducer(n => n + 1, 0);
  useEffect(() => {
    return controller?.subscribe(redraw);
  }, [controller]);
  return controller;
}
