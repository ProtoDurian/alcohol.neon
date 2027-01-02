import { BlurTargetView } from 'expo-blur';
import { Tabs } from 'expo-router/js-tabs';
import { type ComponentRef, useRef } from 'react';
import { View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { usePaper } from '../../src/theme';
import { GlassTabBar } from '../../src/ui';
import { tabIcons } from '../../src/ui/tabs';

export default function HomeTabs() {
  const p = usePaper();
  const target = useRef<ComponentRef<typeof View>>(null);
  return (
    <BlurTargetView ref={target} style={{ flex: 1 }}>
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
    </BlurTargetView>
  );
}
