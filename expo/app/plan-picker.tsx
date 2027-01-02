import type { ComponentProps } from 'react';
import { PlanPickerView } from '../src/features/subscription/planPickerView';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof PlanPickerView>>();

  return props.controller ? <PlanPickerView {...props} /> : null;
}
