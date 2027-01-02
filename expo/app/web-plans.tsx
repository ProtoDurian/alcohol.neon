import type { ComponentProps } from 'react';
import { WebPlansView } from '../src/features/subscription/planPickerView';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof WebPlansView>>();

  return props.controller ? <WebPlansView {...props} /> : null;
}
