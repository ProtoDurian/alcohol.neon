import { useEffect, useRef } from 'react';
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
  async ensureConsent({ replace = false }: { replace?: boolean } = {}): Promise<Result<void>> {
    const { session, options } = this;
    if (session.hasPaymentConsent && !replace) return new Ok(undefined);
    const { userId, generation } = session;
    if (!userId) return new Err(Problem.unauthenticated);
    const current = () =>
      session.userId === userId && session.generation === generation && (options.mounted?.() ?? true);
    try {
      const ui =
        options.confirm && options.showConfirming
          ? null
          : (await import('./consentSheets')).consentSheets(options.sheets);
      const confirm = options.confirm ?? ui?.confirm;
      if (!confirm || !(await confirm())) return new Err(ConsentService.cancelled);
      if (!current()) return new Err(Problem.unauthenticated);
      const customer = await session.payments.ensureCustomer(userId);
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
      const result: ConsentCollectResult = await collector.collect({ customerId, clientSecret });
      if (result.isCancelled) return new Err(ConsentService.cancelled);
      if (result.isFailed)
        return new Err(result.problem ?? Problem.local('Payment setup failed', { type: 'neon:payment' }));
      if (!result.isSuccess && !result.isInProgress)
        return new Err(Problem.local('Payment setup failed', { type: 'neon:payment' }));
      if (!current()) return new Err(Problem.unauthenticated);
      const hide = (options.showConfirming ?? ui?.showConfirming)?.();
      let consent: Result<void>;
      try {
        consent = await this.poll(userId, current);
      } finally {
        hide?.();
      }
      if (consent.ok) await session.refreshConsent();
      return consent;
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
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  return new ConsentService(session, { ...options, sheets, mounted: () => mounted.current });
}
