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
  private readonly key: string;
  private data: Memory = {};
  private loaded?: Promise<void>;
  private retired = false;
  private readonly storage: Storage;
  constructor(options: { storage?: Storage; user?: string } = {}) {
    this.key = options.user ? `billing_notices_${options.user}` : 'billing_notices';
    this.storage = options.storage ?? files;
  }
  private load() {
    if (this.retired) return;
    if (this.loaded) return this.loaded;
    const loading = this.storage
      .read(this.key)
      .then(raw => {
        if (raw && this.loaded === loading) this.data = JSON.parse(raw);
      })
      .catch(() => {
        if (this.loaded === loading) this.data = {};
      });
    this.loaded = loading;
    return this.loaded;
  }
  private async save() {
    try {
      await this.storage.write(this.key, JSON.stringify(this.data));
    } catch {
      /* A notice may show twice. */
    }
  }
  forget(retire = false) {
    this.retired = retire;
    this.data = {};
    this.loaded = undefined;
  }
  async paymentCardClosedToday() {
    await this.load();
    return this.data.payment === day(new Date());
  }
  async closePaymentCard() {
    await this.load();
    if (this.retired) return;
    this.data.payment = day(new Date());
    await this.save();
  }
  async firstKeepNotice(key: string) {
    await this.load();
    if (this.retired) return false;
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
    if (this.retired) return false;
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
    if (this.retired) return;
    const h = this.hint(user);
    h.notNow = (h.notNow ?? 0) + 1;
    h.closedOn = day(today);
    await this.save();
  }
  async thanksNote(user: string, tier: string, today: Date) {
    await this.load();
    if (this.retired) return false;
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
    if (this.retired) return;
    this.hint(user).thanksOk = tier;
    await this.save();
  }
}
export function BillingNotices({ controller }: { controller?: SubscriptionController | null }) {
  const { useEffect, useState } = require('react') as typeof import('react');
  const { View } = require('react-native') as typeof import('react-native');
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
  const [, redraw] = useState(0);
  useEffect(() => {
    if (!c || (!controller && c.today.checked)) return;
    c.today.checked = true;
    let active = true;
    async function check(plan: SubscriptionController) {
      await plan.loadStatus();
      if (!plan.current) return;
      const s = plan.status,
        memory: BillingNoticeMemory = plan.memory;
      if (!s) return;
      if (s.state === 'grace' && !(await memory.paymentCardClosedToday())) {
        if (!plan.current) return;
        plan.today.showing = true;
        if (active) redraw(n => n + 1);
      }
      const end = s.accessEndsAt ?? s.renewsAt;
      if (
        plan.habitsOver > 0 &&
        (await memory.firstKeepNotice(`${plan.comingTier}@${end?.toISOString() ?? 'null'}`)) &&
        active &&
        plan.current
      )
        await showKeepHabitsNotice(nav, sheets, plan);
    }
    void check(c);
    return () => {
      active = false;
    };
  }, [c, controller, nav, sheets]);
  const s = c?.status;
  if (!c?.today.showing || !s) return null;
  const memory: BillingNoticeMemory = c.memory;
  const until = s.graceEndsAt ?? s.accessEndsAt;
  return (
    <View style={{ paddingBottom: 10 }}>
      <StatusCard
        warn
        title="Payment failed"
        body={`You have ${tierLabel(s.planTier ?? s.tier)}${until ? ` until ${dayMonth(until)}` : ''}.`}
        onClose={() => {
          void memory.closePaymentCard();
          c.today.showing = false;
          redraw(n => n + 1);
        }}
        action={<PaperButton label="Fix payment" onPressed={() => nav.push('subscription')} />}
      />
    </View>
  );
}
