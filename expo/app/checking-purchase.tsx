import type { ComponentProps } from 'react';
import { CheckingPurchasePage } from '../src/features/subscription/billingPages';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof CheckingPurchasePage>>();

  return props.controller ? <CheckingPurchasePage {...props} /> : null;
}
