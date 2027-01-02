import type { ComponentProps } from 'react';
import { PaymentFailedPage, StatusCheckPage } from '../src/features/subscription/billingPages';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof StatusCheckPage> & { failed?: boolean }>();
  if (props.failed) return <PaymentFailedPage />;
  return props.controller ? <StatusCheckPage {...props} /> : null;
}
