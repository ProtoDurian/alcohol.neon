import type { ComponentProps } from 'react';
import { KeepHabitsView } from '../src/features/subscription/keepHabitsView';
import { useScreenParams } from '../src/ui';
export default function Screen() {
  const props = useScreenParams<ComponentProps<typeof KeepHabitsView>>();

  return props.controller ? <KeepHabitsView {...props} /> : null;
}
