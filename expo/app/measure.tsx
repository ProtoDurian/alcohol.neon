import { useRouter } from 'expo-router';
import { type ComponentRef, type RefObject, useState } from 'react';
import { Pressable, ScrollView, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Today } from '../src/features/dashboard/Today';
import { Controls, useMeasure } from '../src/Measure';
import { usePaper } from '../src/theme';
import { useReducedMotion } from '../src/ui';
import { HomeBar } from '../src/ui/HomeBar';
import { SetTabTarget } from '../src/ui/surfaces';

export default function Measure() {
  const router = useRouter();
  const p = usePaper();
  const insets = useSafeAreaInsets();
  const still = useReducedMotion();
  const run = useMeasure();
  const [target, setTarget] = useState<RefObject<ComponentRef<typeof View> | null>>();
  return (
    <View style={{ flex: 1 }}>
      <View
        style={{ flex: 1 }}
        pointerEvents="none"
        accessibilityElementsHidden
        importantForAccessibility="no-hide-descendants"
      >
        <SetTabTarget.Provider value={setTarget}>
          <Today measurement={run} />
          <HomeBar target={target} index={0} owed={false} onTap={() => {}} />
        </SetTabTarget.Provider>
      </View>
      {run.step < 0 && (
        <ScrollView
          style={{ maxHeight: '65%', backgroundColor: p.background }}
          contentContainerStyle={{ paddingBottom: insets.bottom }}
        >
          <Pressable accessibilityRole="button" onPress={() => router.back()} style={{ padding: 20, paddingBottom: 0 }}>
            <Text style={{ color: p.accent, fontWeight: '600' }}>Back</Text>
          </Pressable>
          <Controls run={run} still={still} />
        </ScrollView>
      )}
    </View>
  );
}
