import { expect, test } from 'bun:test';
import { BillingStatus } from '../../src/features/subscription/billingStatus';

test('each plan state has its own notice', () => {
  const paid = { tier: 'pro', state: 'active', autoRenew: true, cancelAtPeriodEnd: false, source: 'apple' };
  const notice = (
    options: Partial<typeof paid> & {
      pauseAt?: string;
      endReason?: string;
      nextTier?: string;
      supportRequired?: boolean;
    },
    webLink = false,
  ) => BillingStatus.from({ ...paid, ...options }).notice({ webLink });
  expect(notice({ source: 'web', state: 'grace' })).toBe('webPaymentFailed');
  expect(notice({ source: 'web', state: 'grace' }, true)).toBe('paymentFailed');
  expect(notice({ source: 'google', state: 'paused' })).toBe('paused');
  expect(notice({ source: 'google', pauseAt: '2027-01-22T00:00:00Z' })).toBe('pauseBooked');
  expect(notice({ state: 'ended', endReason: 'refunded' })).toBe('refunded');
  expect(notice({ nextTier: 'free' })).toBe('changeBooked');
  expect(notice({ supportRequired: true })).toBe('conflict');
});
test('older zinc without state treats a paid tier as active', () => {
  const s = BillingStatus.from({ tier: 'pro', cancelAtPeriodEnd: false });
  expect(s.state).toBe('active');
  expect(s.hasAccess).toBeTrue();
  expect(s.source).toBe('web');
  expect(s.notice({ webLink: true })).toBe('none');
});
