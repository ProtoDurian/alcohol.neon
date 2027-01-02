import type { ComponentProps } from 'react';
import { SuccessPage } from '../src/features/subscription/billingPages';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof SuccessPage>>();

  return props.controller ? <SuccessPage {...props} /> : null;
}
