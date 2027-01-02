import { Tabs } from 'expo-router/js-tabs';
import { type ComponentRef, type RefObject, useState } from 'react';
import type { View } from 'react-native';
import { DebtBadge } from '../../src/ui/debtBadge';
import { HomeBar } from '../../src/ui/HomeBar';
import { SetTabTarget } from '../../src/ui/surfaces';

export default function HomeTabs() {
  const [owed, setOwed] = useState(false);
  const [target, setTarget] = useState<RefObject<ComponentRef<typeof View> | null>>();
  return (
    <DebtBadge.Provider value={setOwed}>
      <SetTabTarget.Provider value={setTarget}>
        <Tabs
          backBehavior="firstRoute"
          screenOptions={{ headerShown: false, lazy: true, tabBarStyle: { position: 'absolute' } }}
          tabBar={({ state, emitter, navigateToTab }) => (
            <HomeBar
              target={target}
              index={state.index}
              owed={owed}
              onTap={index => {
                const route = state.routes[index];
                if (!route) return;
                const press = emitter.emit({ type: 'tabPress', target: route.key, canPreventDefault: true });
                if (!press.defaultPrevented && index !== state.index) navigateToTab(route.key);
              }}
            />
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
