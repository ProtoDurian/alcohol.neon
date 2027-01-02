import type { ComponentProps } from 'react';
import { OtherAccountPage } from '../src/features/subscription/billingPages';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof OtherAccountPage>>();

  return props.controller ? <OtherAccountPage {...props} /> : null;
}
