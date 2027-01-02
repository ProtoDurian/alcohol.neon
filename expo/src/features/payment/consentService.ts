import { createElement, useEffect, useRef, useState } from 'react';
import { AppConfig } from '../../config/appConfig';
import { Err, Ok, Problem, type Result } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import type { Sheets } from '../../ui';
import {
  AirwallexConsentCollector,
  type ConsentCollectResult,
  type PaymentConsentCollector,
} from './paymentConsentCollector';

type Session = Pick<SessionController, 'userId' | 'hasPaymentConsent' | 'generation' | 'refreshConsent'> & {
  payments: Pick<SessionController['payments'], 'ensureCustomer' | 'clientSecret' | 'consent'>;
};
type Options = {
  collectorFactory?: () => PaymentConsentCollector;
  confirm?: () => Promise<boolean | undefined>;
  showConfirming?: () => () => void;
  sheets?: Sheets;
  mounted?: () => boolean;
  now?: () => number;
  sleep?: (ms: number) => Promise<void>;
};
export class ConsentService {
  static readonly cancelled = Problem.local('Payment setup cancelled', {
    type: 'neon:payment',
    detail: 'You can set up a payment method later from Settings.',
  });
  constructor(
    private readonly session: Session,
    private readonly options: Options = {},
  ) {}
  get current() {
    return this.options.mounted?.() ?? true;
  }
  async ensureConsent({ replace = false }: { replace?: boolean } = {}): Promise<Result<void>> {
    const { session, options } = this;
    if (!this.current) return new Err(Problem.unauthenticated);
    if (session.hasPaymentConsent && !replace) return new Ok(undefined);
    const { userId, generation } = session;
    if (!userId) return new Err(Problem.unauthenticated);
    const current = () =>
      session.userId === userId && session.generation === generation && (options.mounted?.() ?? true);
    try {
      const confirm = options.confirm ?? (await import('./consentSheets')).consentSheets(options.sheets);
      if (!current()) return new Err(Problem.unauthenticated);
      if (!confirm || !(await confirm())) return new Err(ConsentService.cancelled);
      if (!current()) return new Err(Problem.unauthenticated);
      const customer = await session.payments.ensureCustomer(userId);
      if (!current()) return new Err(Problem.unauthenticated);
      if (!customer.ok) return customer;
      let { customerId, clientSecret } = customer.value;
      if (!clientSecret) {
        const secret = await session.payments.clientSecret(userId);
        if (!secret.ok) return secret;
        customerId ??= secret.value.customerId;
        clientSecret = secret.value.clientSecret;
      }
      if (!current()) return new Err(Problem.unauthenticated);
      const collector =
        options.collectorFactory?.() ?? new AirwallexConsentCollector({ environment: AppConfig.current.airwallexEnv });
      const result: ConsentCollectResult = await collector.collect({ customerId, clientSecret, current });
      if (!current()) return new Err(Problem.unauthenticated);
      if (result.isCancelled) return new Err(ConsentService.cancelled);
      if (result.isFailed)
        return new Err(result.problem ?? Problem.local('Payment setup failed', { type: 'neon:payment' }));
      if (!result.isSuccess && !result.isInProgress)
        return new Err(Problem.local('Payment setup failed', { type: 'neon:payment' }));
      if (!current()) return new Err(Problem.unauthenticated);
      const hide = options.showConfirming?.();
      let consent: Result<void>;
      try {
        consent = await this.poll(userId, current);
      } finally {
        hide?.();
      }
      if (consent.ok && current()) await session.refreshConsent();
      return current() ? consent : new Err(Problem.unauthenticated);
    } catch (error) {
      return new Err(
        Problem.local('Payment setup failed', {
          type: 'neon:payment',
          detail: error instanceof Error ? error.message : String(error),
        }),
      );
    }
  }
  private async poll(userId: string, current: () => boolean): Promise<Result<void>> {
    const now = this.options.now ?? Date.now;
    const sleep = this.options.sleep ?? ((ms: number) => new Promise<void>(resolve => setTimeout(resolve, ms)));
    const start = now();
    let interval = 1000;
    for (let attempt = 1; ; attempt++) {
      if (!current()) return new Err(Problem.unauthenticated);
      const result = await this.session.payments.consent(userId);
      if (!current()) return new Err(Problem.unauthenticated);
      if (result.ok && result.value.hasPaymentConsent) return new Ok(undefined);
      const remaining = 120000 - (now() - start);
      if (remaining <= 0)
        return new Err(
          Problem.local('Payment setup is taking longer than expected', {
            type: 'neon:payment',
            detail:
              "We couldn't confirm your payment method in time. If you completed the card form, check Settings in a moment.",
          }),
        );
      if (attempt >= 5) interval = Math.min(interval * 2, 30000);
      await sleep(Math.min(interval, remaining));
    }
  }
}

export function useConsentService(options: Pick<Options, 'collectorFactory'> = {}) {
  const { useSession } = require('../../session/hooks') as typeof import('../../session/hooks');
  const { useSheets } = require('../../ui') as typeof import('../../ui');
  const session = useSession();
  const sheets = useSheets();
  const mounted = useRef(true);
  const generation = session.generation;
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  const [confirming, setConfirming] = useState(false);
  const { ConsentConfirming } = require('./consentSheets') as typeof import('./consentSheets');
  const service = new ConsentService(session, {
    ...options,
    sheets,
    mounted: () => mounted.current && generation === session.generation,
    showConfirming: () => {
      setConfirming(true);
      return () => setConfirming(false);
    },
  });
  return Object.assign(service, { overlay: confirming ? createElement(ConsentConfirming) : null });
}
