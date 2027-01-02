import { Problem } from '../../core/problem';

type ConsentCollectOutcome = 'success' | 'cancelled' | 'inProgress' | 'failed';
export class ConsentCollectResult {
  private constructor(
    readonly outcome: ConsentCollectOutcome,
    readonly paymentConsentId: string | null = null,
    readonly problem: Problem | null = null,
  ) {}
  static success({ paymentConsentId }: { paymentConsentId?: string | null } = {}) {
    return new ConsentCollectResult('success', paymentConsentId);
  }
  static cancelled() {
    return new ConsentCollectResult('cancelled');
  }
  static inProgress() {
    return new ConsentCollectResult('inProgress');
  }
  static failed(problem: Problem) {
    return new ConsentCollectResult('failed', null, problem);
  }
  get isSuccess() {
    return this.outcome === 'success';
  }
  get isCancelled() {
    return this.outcome === 'cancelled';
  }
  get isInProgress() {
    return this.outcome === 'inProgress';
  }
  get isFailed() {
    return this.outcome === 'failed';
  }
}
type Credentials = { customerId?: string | null; clientSecret?: string | null; current?: () => boolean };
export interface PaymentConsentCollector {
  collect(credentials: Credentials): Promise<ConsentCollectResult>;
}
function failed(title: string, detail: string) {
  return ConsentCollectResult.failed(Problem.local(title, { type: 'neon:payment', detail }));
}
export class AirwallexConsentCollector implements PaymentConsentCollector {
  private static initializing?: Promise<void>;
  constructor(private readonly options: { environment: string; countryCode?: string }) {}
  async collect({ customerId, clientSecret, current }: Credentials) {
    if (!customerId) return failed('Could not start payment setup', 'Missing customer id from the payment service.');
    if (!clientSecret)
      return failed('Could not start payment setup', 'Missing client secret from the payment service.');
    if (this.options.environment !== 'demo')
      return failed('Could not start payment setup', 'This build requires the Airwallex demo environment.');
    try {
      const airwallex = await import('airwallex-payment-react-native');
      // The native bridge resolves asynchronously despite the SDK's void declaration.
      AirwallexConsentCollector.initializing ??= Promise.resolve(airwallex.initialize('demo', false, false)).catch(
        error => {
          AirwallexConsentCollector.initializing = undefined;
          throw error;
        },
      );
      await AirwallexConsentCollector.initializing;
      if (current && !current()) return ConsentCollectResult.cancelled();
      const result = await airwallex.presentCardPaymentFlow({
        type: 'Recurring',
        customerId,
        clientSecret,
        currency: 'USD',
        countryCode: this.options.countryCode ?? 'US',
        amount: 0,
        isBillingRequired: true,
        isEmailRequired: false,
        nextTriggeredBy: airwallex.NextTriggeredBy.Merchant,
        merchantTriggerReason: airwallex.MerchantTriggerReason.Unscheduled,
      });
      return AirwallexConsentCollector.resultOf(result);
    } catch (error) {
      return failed('Payment setup failed', error instanceof Error ? error.message : String(error));
    }
  }
  static resultOf(result: { status: string; paymentConsentId?: string | null }) {
    switch (result.status) {
      case 'success':
        return ConsentCollectResult.success({ paymentConsentId: result.paymentConsentId });
      case 'cancelled':
        return ConsentCollectResult.cancelled();
      case 'inProgress':
        return ConsentCollectResult.inProgress();
      default:
        return failed('Payment setup did not complete', `Unexpected payment result: ${result.status}.`);
    }
  }
}
