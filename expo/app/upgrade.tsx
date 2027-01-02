import type { ComponentProps } from 'react';
import { UpgradeSheet } from '../src/features/subscription/upgradeSheet';
import { useScreenParams } from '../src/ui';
export default function Upgrade() {
  const props = useScreenParams<ComponentProps<typeof UpgradeSheet>>();
  return props.limit ? <UpgradeSheet {...props} /> : null;
}
