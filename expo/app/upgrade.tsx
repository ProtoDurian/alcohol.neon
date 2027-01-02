import { type ComponentProps, useEffect } from 'react';
import { showUpgradeSheet, type UpgradeSheet } from '../src/features/subscription/upgradeSheet';
import { useNavigation, useScreenParams, useSheets } from '../src/ui';

export default function Upgrade() {
  const props = useScreenParams<ComponentProps<typeof UpgradeSheet>>();
  const nav = useNavigation();
  const sheets = useSheets();
  useEffect(() => {
    nav.pop();
    if (props.limit) void showUpgradeSheet(nav, props, sheets);
  }, [nav, props, sheets]);
  return null;
}
