import { beforeEach, describe, expect, test } from 'bun:test';
import { ApiClient } from '../../src/api/client';
import { AppConfig } from '../../src/config/appConfig';
import { Problem } from '../../src/core/problem';
import { repositories } from '../../src/data/repositories';
import { SubscriptionController } from '../../src/features/subscription/subscriptionController';
import {
  RevenueCatBilling,
  type StoreBilling,
  type StoreOutcome,
  type StoreProduct,
  StoreResult,
} from '../../src/services/storeBilling';
import { StoreStorefrontService } from '../../src/services/storefrontService';

function repo(reply: (url: URL, init: RequestInit) => unknown) {
  const api = new ApiClient(
    'https://zinc.test',
    async () => 'token',
    undefined,
    async (path, init) => {
      const result = reply(new URL(path), init);
      return result instanceof Response ? result : Response.json(result);
    },
  );
  return repositories(api).subscriptions;
}
const plans = ['free', 'pro', 'ultimate'].map((key, i) => ({
  key,
  priceCents: [0, 499, 799][i],
  currency: 'USD',
  habitsMax: [5, 15, null][i],
  habitsUnlimited: i === 2,
  skipsMonthly: [3, 5, 10][i],
  vacationWindowsYearly: [0, 2, 5][i],
  freezeBase: [0, 3, 5][i],
  storeProductId: i ? `${key}_monthly` : null,
  storeBasePlanId: i ? 'monthly' : null,
}));
const free = { tier: 'free', cancelAtPeriodEnd: false, state: 'none' };
function controller(
  reply: Parameters<typeof repo>[0],
  countryCode: string | null = 'US',
  launcher = async (_url: string) => true,
) {
  return new SubscriptionController({
    repository: repo(reply),
    storefront: { resolve: async () => ({ platform: countryCode ? 'ios' : 'android', countryCode }) },
    userId: 'user-1',
    launcher,
  });
}
function route(url: URL, variant: string, allowedActions?: string[]) {
  if (url.pathname.endsWith('/plans')) return plans;
  if (url.pathname.endsWith('/cta')) return { variant, tier: 'free', allowedActions };
  return free;
}
for (const country of ['US', null]) {
  test(`load asks for store billing with ${country ? 'platform and storefront' : 'unknown storefront omitted'}`, async () => {
    let seen: URL | undefined;
    const c = controller(url => {
      if (url.pathname.endsWith('/cta')) seen = url;
      return route(url, country ? 'web' : 'store');
    }, country);
    await c.load();
    expect(seen?.pathname).toBe('/api/v1.0/Subscription/user-1/cta');
    expect(seen?.searchParams.get('platform')).toBe(country ? 'ios' : 'android');
    expect(seen?.searchParams.get('storefront')).toBe(country);
    expect(seen?.searchParams.get('storeBilling')).toBe('true');
    expect(c.loading).toBeFalse();
    expect(c.variant).toBe(country ? 'web' : 'store');
    expect(c.tier).toBe('free');
  });
}
for (const [variant, want] of [
  ['web', 'web'],
  ['subscribe', 'web'],
  ['store', 'store'],
  ['manage', 'manage'],
  ['neutral', 'neutral'],
  ['upsell-v2', 'neutral'],
] as const) {
  test(`variant ${variant} maps to ${want}`, async () => {
    const c = controller(url => route(url, variant));
    await c.load();
    expect(c.variant).toBe(want);
  });
}
test('unknown variant offers nothing to buy or manage', async () => {
  const c = controller(url => route(url, 'upsell-v2', ['link_out_v9']));
  await c.load();
  expect(c.actions.canBuy).toBeFalse();
  expect(c.actions.manageWeb).toBeFalse();
  expect(c.actions.manageStore).toBeFalse();
});
test('older zinc subscribe means web checkout only', async () => {
  const c = controller(url => route(url, 'subscribe'));
  await c.load();
  expect(c.actions.checkoutWeb).toBeTrue();
  expect(c.actions.checkoutStore).toBeFalse();
});
test('load failure surfaces the Problem', async () => {
  const c = controller(() => new Response('boom', { status: 500 }));
  await c.load();
  expect(c.loading).toBeFalse();
  expect(c.error).toBeInstanceOf(Problem);
});
class Zinc {
  route = 'store';
  conflict = false;
  storeHas: string | null = null;
  nextTier: string | null = null;
  checkoutBody: unknown;
  updates: string[] = [];
  launched: string[] = [];
  handle = (url: URL, init: RequestInit) => {
    const path = url.pathname;
    if (path.endsWith('/plans')) return plans;
    if (path.endsWith('/cta'))
      return {
        variant: this.storeHas ? 'manage' : 'store',
        tier: this.storeHas ?? 'free',
        allowedActions: this.storeHas ? ['manage_store', 'change_plan', 'restore'] : ['checkout_store', 'restore'],
      };
    if (path.endsWith('/checkout')) {
      const body = JSON.parse(String(init.body));
      this.checkoutBody = body;
      if (this.conflict)
        return Response.json(
          {
            type: 'https://zinc.test/docs/pichu/alcohol/zinc/api/v1/billing_source_conflict',
            title: 'Billing source conflict',
            status: 409,
          },
          { status: 409 },
        );
      return {
        attemptId: '00000000-0000-0000-0000-000000000001',
        route: this.route,
        tier: body.tier,
        storeProductId: this.route === 'store' ? `${body.tier}_monthly` : null,
        storeBasePlanId: 'monthly',
        handoffUrl: this.route === 'web' ? 'https://portal.test/handoff' : null,
        priceCents: 499,
        currency: 'USD',
      };
    }
    if (path.includes('/checkout/')) this.updates.push(JSON.parse(String(init.body)).result);
    return this.storeHas
      ? {
          tier: this.storeHas,
          planTier: this.storeHas,
          nextTier: this.nextTier,
          cancelAtPeriodEnd: false,
          state: 'active',
          source: 'google',
          hasAccess: true,
          autoRenew: true,
          renewsAt: '2027-01-22T00:00:00Z',
        }
      : free;
  };
}
class Store implements StoreBilling {
  company = 'Apple';
  calls: string[] = [];
  price = 'S$6.98';
  syncResult = new StoreResult('purchased');
  outcome: StoreOutcome = 'failed';
  lastError: string | null = null;
  pricesError?: unknown;
  stocked?: Set<string>;
  async signIn(user: string) {
    this.calls.push(`signIn:${user}`);
    return !this.lastError;
  }
  async prices(products: StoreProduct[]) {
    if (this.pricesError) throw this.pricesError;
    return new Map(
      products
        .filter(p => this.stocked?.has(p.productId) ?? true)
        .map(({ productId }) => [productId, { productId, text: this.price, amount: 6.98, currency: 'SGD' }]),
    );
  }
  async sync() {
    this.calls.push('sync');
    return this.syncResult;
  }
  async buy(id: string, options: { replacing?: string | null; deferred?: boolean }) {
    this.calls.push(
      `buy:${id}${options.replacing ? ` from ${options.replacing}` : ''}${options.deferred ? ' deferred' : ''}`,
    );
    return new StoreResult(this.outcome);
  }
  restoreResult = new StoreResult('purchased');
  async restore() {
    return this.restoreResult;
  }
  async manageUrl() {
    return 'https://apps.apple.com/account/subscriptions';
  }
}
describe('buy', () => {
  let zinc: Zinc;
  let store: Store;
  beforeEach(() => {
    zinc = new Zinc();
    store = new Store();
  });
  async function buyer(ios = true) {
    const c = new SubscriptionController({
      repository: repo(zinc.handle),
      storefront: { resolve: async () => ({ platform: ios ? 'ios' : 'android', countryCode: 'SG' }) },
      store,
      userId: 'user-1',
      ios,
      launcher: async url => {
        zinc.launched.push(url);
        return true;
      },
      confirmDelay: 0,
    });
    await c.load();
    return c;
  }
  test('missing price says why', async () => {
    async function why() {
      const c = await buyer();
      await c.loadPrices();
      expect(c.pricesLoaded).toBeTrue();
      return c.pricesError;
    }
    expect(await why()).toBeNull();
    store.stocked = new Set(['pro_monthly']);
    expect(await why()).toBe('The store has no ultimate_monthly.');
    store.pricesError = { code: '10', message: 'Error performing request.' };
    expect(await why()).toBe('Store prices: 10 Error performing request.');
    store.lastError = 'RevenueCat sign-in: 23 Invalid credentials.';
    expect(await why()).toBe(store.lastError);
  });
  test('sync before purchase then zinc confirmation', async () => {
    const c = await buyer();
    store.outcome = 'purchased';
    zinc.storeHas = 'pro';
    expect(await c.buy('pro', { shownPrice: 'S$6.98' })).toBe('confirmed');
    expect(store.calls.slice(-3)).toEqual(['signIn:user-1', 'sync', 'buy:pro_monthly']);
    expect(zinc.checkoutBody).toEqual({ tier: 'pro', platform: 'ios', storefront: 'SG' });
    expect(c.status?.tier).toBe('pro');
  });
  test('new plan and actions appear together', async () => {
    const c = await buyer();
    store.outcome = 'purchased';
    zinc.storeHas = 'ultimate';
    const seen: string[] = [];
    c.subscribe(() => seen.push(`${c.status?.tier} manage=${c.actions.manageStore}`));
    expect(await c.buy('ultimate')).toBe('confirmed');
    expect(seen).toContain('ultimate manage=true');
    expect(seen).not.toContain('ultimate manage=false');
  });
  test('old purchase found by sync avoids second payment', async () => {
    store.syncResult = new StoreResult('purchased', new Set(['pro']));
    zinc.storeHas = 'pro';
    const c = await buyer();
    expect(await c.buy('pro')).toBe('confirmed');
    expect(store.calls.some(x => x.startsWith('buy'))).toBeFalse();
  });
  test('web uses external browser without store purchase', async () => {
    zinc.route = 'web';
    const c = await buyer();
    expect(await c.buy('pro')).toBe('webOpened');
    expect(zinc.launched).toEqual(['https://portal.test/handoff']);
    expect(store.calls.filter(x => x !== 'signIn:user-1')).toEqual([]);
  });
  test('second paid source refused before store opens', async () => {
    zinc.conflict = true;
    const c = await buyer();
    expect(await c.buy('pro')).toBe('conflict');
    expect(store.calls.filter(x => x === 'sync' || x.startsWith('buy'))).toEqual([]);
  });
  test('changed price stops purchase', async () => {
    const c = await buyer();
    store.price = 'S$7.48';
    expect(await c.buy('pro', { shownPrice: 'S$6.98' })).toBe('priceChanged');
    expect(store.calls.some(x => x.startsWith('buy'))).toBeFalse();
    expect(zinc.updates).toEqual(['closed']);
  });
  for (const [outcome, update] of [
    ['pending', 'pending'],
    ['cancelled', 'closed'],
    ['unsure', null],
    ['failed', 'closed'],
  ] as const) {
    test(`Android ${outcome} checkout`, async () => {
      store.outcome = outcome;
      const c = await buyer(false);
      expect(await c.buy('pro')).toBe(outcome);
      expect(zinc.updates).toEqual(update ? [update] : []);
    });
  }
  test('iPhone cancel with existing Apple plan confirmed by zinc', async () => {
    const c = await buyer();
    store.outcome = 'cancelled';
    zinc.storeHas = 'pro';
    expect(await c.buy('pro')).toBe('confirmed');
  });
  test('store account pays for another account', async () => {
    store.syncResult = new StoreResult('otherAccount');
    const c = await buyer();
    expect(await c.buy('pro')).toBe('otherAccount');
    expect(store.calls.some(x => x.startsWith('buy'))).toBeFalse();
  });
  test('Android downgrade replaces old product at renewal', async () => {
    zinc.storeHas = 'ultimate';
    const c = await buyer(false);
    store.outcome = 'purchased';
    zinc.nextTier = 'pro';
    expect(await c.changePlan('pro')).toBe('confirmed');
    expect(store.calls).toContain('buy:pro_monthly from ultimate_monthly deferred');
  });
  test('double tap is single-flight and a relaunch syncs the first purchase before buying again', async () => {
    const c = await buyer();
    store.outcome = 'purchased';
    const first = c.buy('pro');
    expect(await c.buy('pro')).toBe('checking');
    expect(await first).toBe('checking');
    c.dispose();
    store.syncResult = new StoreResult('purchased', new Set(['pro']));
    zinc.storeHas = 'pro';
    const relaunched = await buyer();
    expect(await relaunched.buy('pro')).toBe('confirmed');
    expect(store.calls.filter(call => call.startsWith('buy:'))).toEqual(['buy:pro_monthly']);
  });
  test('price lookup failure stops checkout and allows retry', async () => {
    const c = await buyer();
    store.pricesError = new Error('offline');
    expect(await c.buy('pro', { shownPrice: store.price })).toBe('failed');
    expect(c.busy).toBeFalse();
    expect(c.pricesError).toContain('offline');
    expect(store.calls.some(call => call.startsWith('buy:'))).toBeFalse();
  });
  test('upgrade uses prorated replacement and waits for the requested tier', async () => {
    zinc.storeHas = 'pro';
    const c = await buyer(false);
    store.outcome = 'purchased';
    expect(await c.changePlan('ultimate')).toBe('checking');
    expect(store.calls).toContain('buy:ultimate_monthly from pro_monthly');
    expect(await c.checkStatus('ultimate')).toBeFalse();
    zinc.storeHas = 'ultimate';
    expect(await c.checkStatus('ultimate')).toBeTrue();
  });
  test('restore distinguishes missing, already active, newly recovered and other-account purchases', async () => {
    const c = await buyer();
    expect(await c.restore()).toBe('nothingFound');
    zinc.storeHas = 'pro';
    expect(await c.restore()).toBe('confirmed');
    expect(c.restoredWasActive).toBeFalse();
    expect(await c.restore()).toBe('confirmed');
    expect(c.restoredWasActive).toBeTrue();
    store.restoreResult = new StoreResult('otherAccount');
    expect(await c.restore()).toBe('otherAccount');
    for (const outcome of ['unsure', 'failed', 'unavailable'] as const) {
      store.restoreResult = new StoreResult(outcome);
      expect(await c.restore()).toBe('checkFailed');
    }
  });
  test('sign-out clears Today and stops a stale checkout before purchase', async () => {
    const listeners = new Set<() => void>();
    const session = {
      generation: 1,
      userId: 'user-1',
      subscribe(listener: () => void) {
        listeners.add(listener);
        return () => {
          listeners.delete(listener);
        };
      },
    };
    const c = new SubscriptionController({
      repository: repo(zinc.handle),
      storefront: { resolve: async () => ({ platform: 'android', countryCode: 'SG' }) },
      store,
      session,
      userId: session.userId,
    });
    await c.load();
    c.today.showing = c.today.checked = c.today.hintChecked = true;
    c.today.hint = 'upgrade';
    store.sync = async () => {
      session.userId = 'user-2';
      session.generation++;
      for (const listener of listeners) listener();
      return new StoreResult('purchased');
    };
    expect(await c.buy('pro')).toBe('unavailable');
    expect(c.status).toBeNull();
    expect(c.plans).toEqual([]);
    expect(c.today).toEqual({ checked: false, showing: false, hintChecked: false, hint: null });
    expect(listeners.size).toBe(0);
    expect(await c.buy('pro')).toBe('unavailable');
    expect(await c.restore()).toBe('unavailable');
    expect(store.calls.some(call => call.startsWith('buy:'))).toBeFalse();
  });
  test('store success alone cannot confirm a plan', async () => {
    const c = await buyer();
    store.outcome = 'purchased';
    expect(await c.buy('pro')).toBe('checking');
  });
});
test('RevenueCat error outcomes', () => {
  for (const [code, outcome] of [
    ['1', 'cancelled'],
    ['20', 'pending'],
    ['2', 'unsure'],
    ['10', 'unsure'],
    ['7', 'otherAccount'],
    ['3', 'failed'],
  ] as const) {
    expect(RevenueCatBilling.outcomeOf(code)).toBe(outcome);
  }
});
for (const mode of ['https', 'invalid', 'denied', 'no browser']) {
  test(`portal ${mode}`, async () => {
    const launched: string[] = [];
    const url = mode === 'invalid' ? 'javascript:alert(1)' : 'https://portal.test/auth/handoff?one_time_token=abc';
    const c = controller(
      (path, init) => {
        expect(path.pathname).toBe('/api/v1.0/Auth/web-handoff');
        expect(JSON.parse(String(init.body))).toMatchObject({ platform: 'ios', storefront: 'US' });
        return mode === 'denied'
          ? Response.json(
              { title: 'Handoff Not Available', status: 403, type: 'handoff_not_available' },
              { status: 403 },
            )
          : { url, expiresInSeconds: 300 };
      },
      'US',
      async link => {
        launched.push(link);
        return mode !== 'no browser';
      },
    );
    await c.openPortal();
    expect(launched).toEqual(mode === 'invalid' || mode === 'denied' ? [] : [url]);
    expect(c.opening).toBeFalse();
    if (mode === 'https') expect(c.openError).toBeNull();
    else expect(c.openError).toBeInstanceOf(Problem);
    if (mode === 'denied') expect(c.openError?.status).toBe(403);
  });
}
test('country lookup caches late answers and retries errors', async () => {
  let calls = 0;
  const store = new StoreStorefrontService(
    async () => {
      calls++;
      if (calls === 1) throw new Error('offline');
      await Bun.sleep(20);
      return 'USA';
    },
    'ios',
    5,
  );
  expect((await store.resolve()).countryCode).toBeNull();
  expect((await store.resolve()).countryCode).toBeNull();
  await Bun.sleep(25);
  expect((await store.resolve()).countryCode).toBe('US');
  expect(calls).toBe(2);
});

test('web cancel applies the returned plan and reports a failed cancellation', async () => {
  let failed = false;
  const c = controller(url => {
    if (!url.pathname.endsWith('/cancel')) return route(url, 'manage');
    return failed
      ? new Response('unavailable', { status: 503 })
      : {
          tier: 'pro',
          source: 'web',
          state: 'active',
          hasAccess: true,
          autoRenew: false,
          cancelAtPeriodEnd: true,
        };
  });
  await c.load();
  expect(await c.cancelWeb()).toBeNull();
  expect(c.status?.autoRenew).toBeFalse();
  failed = true;
  expect(await c.cancelWeb()).toBeInstanceOf(Problem);
  expect(c.busy).toBeFalse();
});

test('test-store gate refuses each mismatch and switches the native account before reuse', async () => {
  const app = 'cloud.durian.pichu.alcohol.neon.app';
  const calls: string[] = [];
  let user = '';
  const sdk = {
    isConfigured: async () => !!user,
    configure: ({ appUserID }: { appUserID?: string | null }) => {
      user = appUserID ?? '';
      calls.push('configure');
    },
    getAppUserID: async () => user,
    logIn: async (id: string) => {
      user = id;
      calls.push('switch');
    },
  };
  function billing(applicationId: string, landscape: 'pichu' | 'raichu', key: string) {
    return new RevenueCatBilling({
      config: { ...AppConfig.current, landscape, revenueCatGoogleKey: key },
      native: async () => ({ applicationId, ios: false, sdk }),
    });
  }
  expect(await billing('other', 'pichu', 'test_fixture').signIn('a')).toBeFalse();
  expect(await billing(app, 'raichu', 'test_fixture').signIn('a')).toBeFalse();
  expect(await billing(app, 'pichu', 'wrong').signIn('a')).toBeFalse();
  expect(calls).toEqual([]);
  const store = billing(app, 'pichu', 'test_fixture');
  expect(await store.signIn('a')).toBeTrue();
  expect(await store.signIn('a')).toBeTrue();
  expect(await store.signIn('b')).toBeTrue();
  expect(user).toBe('b');
  expect(calls).toEqual(['configure', 'switch']);
  expect(await store.signIn('a', () => false)).toBeFalse();
  expect(user).toBe('b');
});
