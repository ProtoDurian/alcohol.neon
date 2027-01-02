import type { ComponentProps } from 'react';
import { RestorePage } from '../src/features/subscription/billingPages';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof RestorePage>>();

  return props.controller ? <RestorePage {...props} /> : null;
}
