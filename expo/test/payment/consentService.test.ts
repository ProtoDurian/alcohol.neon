import { expect, test } from 'bun:test';
import { Err, Ok, Problem } from '../../src/core/problem';
import { ConsentService } from '../../src/features/payment/consentService';
import { AirwallexConsentCollector, ConsentCollectResult } from '../../src/features/payment/paymentConsentCollector';

function setup(confirmed = true, result = ConsentCollectResult.cancelled()) {
  const calls: string[] = [];
  let elapsed = 0;
  const delays: number[] = [];
  const session = {
    userId: 'user-1',
    hasPaymentConsent: false,
    generation: 1,
    payments: {
      async ensureCustomer() {
        calls.push('customers');
        return new Ok({ customerId: 'c1', clientSecret: 's1' as string | null });
      },
      async clientSecret() {
        calls.push('client-secret');
        return new Ok({ customerId: 'c2', clientSecret: 's2' });
      },
      async consent(): Promise<Ok<{ hasPaymentConsent: boolean }> | Err> {
        calls.push('consent');
        return new Ok({ hasPaymentConsent: true });
      },
    },
    async refreshConsent() {
      calls.push('refresh');
      return new Ok({ hasPaymentConsent: true });
    },
  };
  const service = new ConsentService(session, {
    collectorFactory: () => ({
      async collect({ customerId, clientSecret }) {
        calls.push(`collect ${customerId} ${clientSecret}`);
        return result;
      },
    }),
    confirm: async () => {
      calls.push('explain');
      return confirmed;
    },
    showConfirming: () => {
      calls.push('show');
      return () => calls.push('hide');
    },
    now: () => elapsed,
    sleep: async ms => {
      delays.push(ms);
      elapsed += ms;
    },
  });
  return { service, session, calls, delays };
}
for (const confirmed of [false, true]) {
  test(
    confirmed ? 'Continue provisions the customer and opens the card form' : 'Not now cancels before customer creation',
    async () => {
      const { service, calls } = setup(confirmed);
      const result = await service.ensureConsent();
      expect(result.ok).toBeFalse();
      if (!result.ok) expect(result.problem).toBe(ConsentService.cancelled);
      expect(calls).toEqual(confirmed ? ['explain', 'customers', 'collect c1 s1'] : ['explain']);
    },
  );
}
test('existing consent skips setup unless replacing the card', async () => {
  const { service, session, calls } = setup();
  session.hasPaymentConsent = true;
  expect((await service.ensureConsent()).ok).toBeTrue();
  expect(calls).toEqual([]);
  await service.ensureConsent({ replace: true });
  expect(calls).toContain('collect c1 s1');
});
test('missing secret fetches the fallback while retaining the customer', async () => {
  const { service, session, calls } = setup(true, ConsentCollectResult.inProgress());
  session.payments.ensureCustomer = async () => new Ok({ customerId: 'c1', clientSecret: null });
  expect((await service.ensureConsent()).ok).toBeTrue();
  expect(calls).toEqual(['explain', 'client-secret', 'collect c1 s2', 'show', 'consent', 'hide', 'refresh']);
});
test('poll retries transient errors and caps the last wait at two minutes', async () => {
  const { service, session, delays, calls } = setup(true, ConsentCollectResult.success());
  session.payments.consent = async () => new Err(Problem.network(new Error('offline')));
  const result = await service.ensureConsent();
  expect(delays).toEqual([1000, 1000, 1000, 1000, 2000, 4000, 8000, 16000, 30000, 30000, 26000]);
  expect(calls.at(-1)).toBe('hide');
  if (result.ok) throw new Error('Unexpected consent');
  expect(result.problem.title).toBe('Payment setup is taking longer than expected');
});
test('missing credentials stop before the native card sheet', async () => {
  const collector = new AirwallexConsentCollector({ environment: 'demo' });
  for (const [customerId, clientSecret, field] of [
    [null, 's1', 'customer id'],
    ['c1', '', 'client secret'],
  ]) {
    const result = await collector.collect({ customerId, clientSecret });
    expect(result.isFailed).toBeTrue();
    expect(result.problem?.detail).toBe(`Missing ${field} from the payment service.`);
  }
});
test('non-demo environments refuse the card sheet', async () => {
  const collector = new AirwallexConsentCollector({ environment: 'production' });
  const result = await collector.collect({ customerId: 'c1', clientSecret: 's1' });
  expect(result.isFailed).toBeTrue();
});

test('native card results preserve the outcome and consent id', () => {
  for (const status of ['success', 'cancelled', 'inProgress'] as const) {
    const result = AirwallexConsentCollector.resultOf({ status, paymentConsentId: 'consent' });
    expect(result.outcome).toBe(status);
    expect(result.paymentConsentId).toBe(status === 'success' ? 'consent' : null);
  }
  expect(AirwallexConsentCollector.resultOf({ status: 'unexpected' }).isFailed).toBeTrue();
});
test('leaving the screen or changing account during setup prevents opening the card form', async () => {
  for (const change of ['unmount', 'account']) {
    const { session, calls } = setup();
    let mounted = true;
    session.payments.ensureCustomer = async () => {
      if (change === 'account') session.userId = 'user-2';
      else mounted = false;
      return new Ok({ customerId: 'c1', clientSecret: 's1' });
    };
    const service = new ConsentService(session, {
      mounted: () => mounted,
      confirm: async () => true,
      collectorFactory: () => ({
        collect: async () => {
          calls.push('collect');
          return ConsentCollectResult.success();
        },
      }),
    });
    const result = await service.ensureConsent();
    expect(!result.ok && result.problem).toBe(Problem.unauthenticated);
    expect(calls).toEqual([]);
  }
});
test('an account change during confirmation cannot refresh the next user’s consent', async () => {
  const { session, service, calls } = setup(true, ConsentCollectResult.success());
  session.payments.consent = async () => {
    session.generation++;
    return new Ok({ hasPaymentConsent: true });
  };
  expect((await service.ensureConsent()).ok).toBeFalse();
  expect(calls.at(-1)).toBe('hide');
  expect(calls).not.toContain('refresh');
});
