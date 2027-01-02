import type { ComponentRef, RefObject } from 'react';
import { View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { usePaper } from '../theme';
import { GlassTabBar } from './page';
import { tabIcons } from './tabs';

export function HomeBar({
  target,
  index,
  owed,
  onTap,
}: {
  target?: RefObject<ComponentRef<typeof View> | null>;
  index: number;
  owed: boolean;
  onTap: (index: number) => void;
}) {
  const p = usePaper();
  return (
    <View style={{ position: 'absolute', left: 0, right: 0, bottom: 0 }}>
      <GlassTabBar
        target={target}
        index={index}
        onTap={onTap}
        tabs={tabIcons.map(({ label, path }, i) => ({
          label,
          badge: label === 'Me' && owed,
          badgeLabel: 'You owe money',
          icon: (
            <Svg
              width={24}
              height={24}
              stroke={i === index ? p.accent : p.muted}
              strokeWidth={2}
              strokeLinejoin="round"
              strokeLinecap="round"
              fill="none"
            >
              <Path d={path} />
            </Svg>
          ),
        }))}
      />
    </View>
  );
}
