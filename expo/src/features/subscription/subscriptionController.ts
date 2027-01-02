// STUB S4
import type { PlanRes } from '../../api/zinc';
import type { SessionController } from '../../session/controller';

export class SubscriptionController {
  subscribe = (_listener: () => void) => () => {};
  dispose() {}
  get tier(): string | null {
    return null;
  }
  get actions() {
    return { canBuy: false };
  }
  get plan(): PlanRes | null {
    return null;
  }
  get nextPlan(): PlanRes | null | undefined {
    return null;
  }
  async load() {}
  async loadStatus() {}
}
export function subscriptionControllerFor(_session: SessionController): SubscriptionController | null {
  return null;
}
