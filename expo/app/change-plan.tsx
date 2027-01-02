import type { ComponentProps } from 'react';
import { ChangePlanView } from '../src/features/subscription/changePlanView';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof ChangePlanView>>();

  return props.controller ? <ChangePlanView {...props} /> : null;
}
