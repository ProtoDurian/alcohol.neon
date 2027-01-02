import type { PendingPurchaseRes, SubscriptionCtaRes, SubscriptionRes } from '../../api/zinc';
export type BillingSource = 'none' | 'web' | 'apple' | 'google';
export type BillingState = 'none' | 'active' | 'grace' | 'retrying' | 'paused' | 'ended';
export type PlanNotice =
  | 'none'
  | 'conflict'
  | 'paymentFailed'
  | 'webPaymentFailed'
  | 'retrying'
  | 'pauseBooked'
  | 'paused'
  | 'cancelled'
  | 'changeBooked'
  | 'ended'
  | 'refunded'
  | 'revoked';
export class BillingActions {
  private readonly actions: Set<string>;
  constructor(actions?: Iterable<string> | null) {
    this.actions = new Set(actions);
  }
  get checkoutWeb() {
    return this.actions.has('checkout_web');
  }
  get checkoutStore() {
    return this.actions.has('checkout_store');
  }
  get canBuy() {
    return this.checkoutWeb || this.checkoutStore;
  }
  get manageWeb() {
    return this.actions.has('manage_web');
  }
  get cancelInApp() {
    return this.actions.has('cancel_in_app');
  }
  get manageStore() {
    return this.actions.has('manage_store');
  }
  get changePlan() {
    return this.actions.has('change_plan');
  }
  get restore() {
    return this.actions.has('restore');
  }
  static fromCta(cta: SubscriptionCtaRes) {
    if (cta.allowedActions) return new BillingActions(cta.allowedActions);
    switch (cta.variant) {
      case 'subscribe':
        return new BillingActions(['checkout_web']);
      case 'manage':
        return new BillingActions(['manage_web']);
      default:
        return new BillingActions();
    }
  }
}
type StatusOptions = {
  tier: string;
  planTier?: string | null;
  nextTier?: string | null;
  source?: BillingSource;
  state?: BillingState;
  hasAccess?: boolean;
  autoRenew?: boolean;
  supportRequired?: boolean;
  renewsAt?: Date | null;
  accessEndsAt?: Date | null;
  graceEndsAt?: Date | null;
  pauseAt?: Date | null;
  resumeAt?: Date | null;
  endedAt?: Date | null;
  endReason?: string | null;
  pending?: PendingPurchaseRes | null;
  checkedAt?: Date | null;
};
function at(value?: string | null) {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.valueOf()) ? null : date;
}
export class BillingStatus {
  readonly tier: string;
  readonly planTier: string | null;
  readonly nextTier: string | null;
  readonly source: BillingSource;
  readonly state: BillingState;
  readonly hasAccess: boolean;
  readonly autoRenew: boolean;
  readonly supportRequired: boolean;
  readonly renewsAt: Date | null;
  readonly accessEndsAt: Date | null;
  readonly graceEndsAt: Date | null;
  readonly pauseAt: Date | null;
  readonly resumeAt: Date | null;
  readonly endedAt: Date | null;
  readonly endReason: string | null;
  readonly pending: PendingPurchaseRes | null;
  readonly checkedAt: Date | null;
  constructor(options: StatusOptions) {
    this.tier = options.tier;
    this.planTier = options.planTier ?? null;
    this.nextTier = options.nextTier ?? null;
    this.source = options.source ?? 'none';
    this.state = options.state ?? 'none';
    this.hasAccess = options.hasAccess ?? false;
    this.autoRenew = options.autoRenew ?? false;
    this.supportRequired = options.supportRequired ?? false;
    this.renewsAt = options.renewsAt ?? null;
    this.accessEndsAt = options.accessEndsAt ?? null;
    this.graceEndsAt = options.graceEndsAt ?? null;
    this.pauseAt = options.pauseAt ?? null;
    this.resumeAt = options.resumeAt ?? null;
    this.endedAt = options.endedAt ?? null;
    this.endReason = options.endReason ?? null;
    this.pending = options.pending ?? null;
    this.checkedAt = options.checkedAt ?? null;
  }
  static from(r: SubscriptionRes) {
    let state: BillingState = 'none';
    switch (r.state) {
      case 'active':
      case 'grace':
      case 'retrying':
      case 'paused':
      case 'ended':
        state = r.state;
        break;
      case null:
      case undefined:
        if ((r.tier ?? 'free') !== 'free') state = 'active';
    }
    const source =
      r.source === 'apple' || r.source === 'google' || r.source === 'web'
        ? r.source
        : state === 'none'
          ? 'none'
          : 'web';
    return new BillingStatus({
      tier: (r.tier ?? 'free').toLowerCase(),
      planTier: (r.planTier ?? r.tier)?.toLowerCase(),
      nextTier: r.nextTier?.toLowerCase(),
      source,
      state,
      hasAccess: r.hasAccess ?? (state === 'active' || state === 'grace'),
      autoRenew: r.autoRenew ?? !r.cancelAtPeriodEnd,
      supportRequired: r.supportRequired ?? false,
      renewsAt: at(r.renewsAt) ?? (r.state == null ? at(r.periodEnd) : null),
      accessEndsAt: at(r.accessEndsAt),
      graceEndsAt: at(r.graceEndsAt),
      pauseAt: at(r.pauseAt),
      resumeAt: at(r.resumeAt),
      endedAt: at(r.endedAt),
      endReason: r.endReason,
      pending: r.pending,
      checkedAt: r.checkedAt,
    });
  }
  get paid() {
    return this.tier !== 'free';
  }
  get store() {
    return this.source === 'apple' || this.source === 'google';
  }
  get waiting() {
    return this.pending != null && !this.pending.expired;
  }
  get pendingExpired() {
    return this.pending?.expired ?? false;
  }
  get downgradeBooked() {
    return this.hasAccess && this.nextTier != null && this.nextTier !== this.planTier;
  }
  notice({ webLink }: { webLink: boolean }): PlanNotice {
    if (this.supportRequired) return 'conflict';
    switch (this.state) {
      case 'grace':
        return this.store || webLink ? 'paymentFailed' : 'webPaymentFailed';
      case 'retrying':
        return 'retrying';
      case 'paused':
        return 'paused';
      case 'ended':
        return this.endReason === 'refunded' || this.endReason === 'revoked' ? this.endReason : 'ended';
      case 'active':
        if (this.pauseAt) return 'pauseBooked';
        if (this.downgradeBooked) return 'changeBooked';
        if (!this.autoRenew) return 'cancelled';
        return 'none';
      case 'none':
        return 'none';
    }
  }
}
