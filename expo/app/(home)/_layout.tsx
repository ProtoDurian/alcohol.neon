import { Tabs } from 'expo-router/js-tabs';
import { type ComponentRef, type RefObject, useState } from 'react';
import { View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { usePaper } from '../../src/theme';
import { GlassTabBar } from '../../src/ui';
import { DebtBadge } from '../../src/ui/debtBadge';
import { SetTabTarget } from '../../src/ui/surfaces';
import { tabIcons } from '../../src/ui/tabs';

export default function HomeTabs() {
  const p = usePaper();
  const [owed, setOwed] = useState(false);
  const [target, setTarget] = useState<RefObject<ComponentRef<typeof View> | null>>();
  return (
    <DebtBadge.Provider value={setOwed}>
      <SetTabTarget.Provider value={setTarget}>
        <Tabs
          backBehavior="firstRoute"
          screenOptions={{ headerShown: false, lazy: true, tabBarStyle: { position: 'absolute' } }}
          tabBar={({ state, emitter, navigateToTab }) => (
            <View style={{ position: 'absolute', left: 0, right: 0, bottom: 0 }}>
              <GlassTabBar
                target={target}
                index={state.index}
                onTap={index => {
                  const route = state.routes[index];
                  if (!route) return;
                  const press = emitter.emit({ type: 'tabPress', target: route.key, canPreventDefault: true });
                  if (!press.defaultPrevented && index !== state.index) navigateToTab(route.key);
                }}
                tabs={tabIcons.map(({ label, path }, index) => ({
                  label,
                  badge: label === 'Me' && owed,
                  badgeLabel: 'You owe money',
                  icon: (
                    <Svg
                      width={24}
                      height={24}
                      stroke={index === state.index ? p.accent : p.muted}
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
          )}
        >
          <Tabs.Screen name="index" />
          <Tabs.Screen name="friends" />
          <Tabs.Screen name="me" />
        </Tabs>
      </SetTabTarget.Provider>
    </DebtBadge.Provider>
  );
}
