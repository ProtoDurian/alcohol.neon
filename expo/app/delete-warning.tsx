import type { ComponentProps } from 'react';
import { DeleteWarningView } from '../src/features/subscription/deleteWarning';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof DeleteWarningView>>();

  return props.controller ? <DeleteWarningView {...props} /> : null;
}
