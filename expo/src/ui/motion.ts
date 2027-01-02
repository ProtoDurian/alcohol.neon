import { useEffect, useState } from 'react';
import { AccessibilityInfo } from 'react-native';
import { useReducedMotion as initialMotion } from 'react-native-reanimated';
export function useReducedMotion() {
  const [still, setStill] = useState(initialMotion());
  useEffect(() => {
    const sub = AccessibilityInfo.addEventListener('reduceMotionChanged', setStill);
    return () => sub.remove();
  }, []);
  return still;
}
