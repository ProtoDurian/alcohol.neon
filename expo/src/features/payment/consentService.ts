// STUB S4
import { Err, Problem, type Result } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import type { consentSheets } from './consentSheets';
export class ConsentService {
  static readonly cancelled = Problem.local('Payment setup cancelled', {
    type: 'neon:payment',
    detail: 'You can set up a payment method later from Settings.',
  });
  constructor(
    readonly session: SessionController,
    readonly options: ReturnType<typeof consentSheets>,
  ) {}
  async ensureConsent(_options: { replace?: boolean } = {}): Promise<Result<void>> {
    return new Err(ConsentService.cancelled);
  }
}
