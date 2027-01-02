import type { SubscriptionController } from '../src/features/subscription/subscriptionController';
import { SubscriptionView } from '../src/features/subscription/subscriptionView';
import { useScreenParams } from '../src/ui';
export default function Subscription() {
  const { controller } = useScreenParams<{ controller?: SubscriptionController }>();
  return <SubscriptionView controller={controller} />;
}
