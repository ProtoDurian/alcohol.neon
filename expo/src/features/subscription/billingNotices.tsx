import { files, type Storage } from '../../config/storage';
import type { SubscriptionController } from './subscriptionController';

type Hint = {
  notNow?: number;
  upgradeOn?: string;
  closedOn?: string;
  thanks?: string;
  thanksOk?: string;
  thanksOn?: string;
};
type Memory = { payment?: string; keep?: string; hint?: Record<string, Hint> };
function day(date: Date) {
  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-');
}
export class BillingNoticeMemory {
  static readonly instance = new BillingNoticeMemory();
  private data: Memory = {};
  private loaded?: Promise<void>;
  private readonly storage: Storage;
  constructor(options: { storage?: Storage } = {}) {
    this.storage = options.storage ?? files;
  }
  private load() {
    this.loaded ??= this.storage
      .read('billing_notices')
      .then(raw => {
        if (raw) this.data = JSON.parse(raw);
      })
      .catch(() => {
        this.data = {};
      });
    return this.loaded;
  }
  private async save() {
    try {
      await this.storage.write('billing_notices', JSON.stringify(this.data));
    } catch {
      /* A notice may show twice. */
    }
  }
  forget() {
    this.data = {};
    this.loaded = undefined;
  }
  async paymentCardClosedToday() {
    await this.load();
    return this.data.payment === day(new Date());
  }
  async closePaymentCard() {
    await this.load();
    this.data.payment = day(new Date());
    await this.save();
  }
  async firstKeepNotice(key: string) {
    await this.load();
    if (this.data.keep === key) return false;
    this.data.keep = key;
    await this.save();
    return true;
  }
  private hint(user: string) {
    this.data.hint ??= {};
    this.data.hint[user] ??= {};
    return this.data.hint[user];
  }
  async upgradeNote(user: string, today: Date) {
    await this.load();
    const h = this.hint(user),
      date = day(today);
    const shown = Date.parse(h.upgradeOn ?? '');
    const due =
      (h.notNow ?? 0) < 2 &&
      h.closedOn !== date &&
      (!Number.isFinite(shown) || h.upgradeOn === date || Date.parse(date) - shown >= 30 * 86400000);
    if (due && h.upgradeOn !== date) {
      h.upgradeOn = date;
      await this.save();
    }
    return due;
  }
  async upgradeNotNow(user: string, today: Date) {
    await this.load();
    const h = this.hint(user);
    h.notNow = (h.notNow ?? 0) + 1;
    h.closedOn = day(today);
    await this.save();
  }
  async thanksNote(user: string, tier: string, today: Date) {
    await this.load();
    const h = this.hint(user),
      date = day(today);
    if (h.thanksOk === tier) return false;
    if (h.thanks === tier) return h.thanksOn === date;
    h.thanks = tier;
    h.thanksOn = date;
    await this.save();
    return true;
  }
  async thanksOk(user: string, tier: string) {
    await this.load();
    this.hint(user).thanksOk = tier;
    await this.save();
  }
}
let last: SubscriptionController | null = null;
let checked = false;
let showing = false;
export function BillingNotices({ controller }: { controller?: SubscriptionController | null }) {
  const { useEffect, useState } = require('react') as typeof import('react');
  const { useNavigation, useSheets, PaperButton } = require('../../ui') as typeof import('../../ui');
  const { useSubscriptionController } =
    require('./subscriptionController') as typeof import('./subscriptionController');
  const { dayMonth } = require('./billingPages') as typeof import('./billingPages');
  const { StatusCard } = require('./billingWidgets') as typeof import('./billingWidgets');
  const { showKeepHabitsNotice } = require('./keepHabitsView') as typeof import('./keepHabitsView');
  const { tierLabel } = require('./tier') as typeof import('./tier');
  const c = useSubscriptionController(controller),
    nav = useNavigation(),
    sheets = useSheets();
  const [show, setShow] = useState(showing);
  useEffect(() => {
    if (!c || (!controller && checked)) return;
    checked = true;
    let active = true;
    async function check(plan: SubscriptionController) {
      await plan.loadStatus();
      last = plan;
      const s = plan.status,
        memory: BillingNoticeMemory = BillingNoticeMemory.instance;
      if (!s) return;
      if (s.state === 'grace' && !(await memory.paymentCardClosedToday())) {
        showing = true;
        if (active) setShow(true);
      }
      const end = s.accessEndsAt ?? s.renewsAt;
      if (
        plan.habitsOver > 0 &&
        (await memory.firstKeepNotice(`${plan.comingTier}@${end?.toISOString() ?? 'null'}`)) &&
        active
      )
        await showKeepHabitsNotice(nav, sheets, plan);
    }
    void check(c);
    return () => {
      active = false;
    };
  }, [c, controller, nav, sheets]);
  const s = last?.status;
  if (!show || !s) return null;
  const until = s.graceEndsAt ?? s.accessEndsAt;
  return (
    <StatusCard
      warn
      title="Payment failed"
      body={`You have ${tierLabel(s.planTier ?? s.tier)}${until ? ` until ${dayMonth(until)}` : ''}.`}
      onClose={() => {
        void BillingNoticeMemory.instance.closePaymentCard();
        showing = false;
        setShow(false);
      }}
      action={<PaperButton label="Fix payment" onPressed={() => nav.push('subscription')} />}
    />
  );
}
