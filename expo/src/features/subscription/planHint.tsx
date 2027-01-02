import type { SubscriptionController } from './subscriptionController';
export function PlanHint(_props: {
  user: string;
  daysUsed: number;
  controller?: SubscriptionController | null;
  today?: Date;
}) {
  return null;
}
PlanHint.reset = () => {};
