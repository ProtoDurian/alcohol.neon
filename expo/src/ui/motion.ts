import { useIsFocused, usePathname } from 'expo-router';
import { createContext, useContext, useEffect, useState } from 'react';
import { AccessibilityInfo, AppState } from 'react-native';
import { useReducedMotion as initialMotion } from 'react-native-reanimated';
import { inSight } from './landing';

export const MotionEnabled = createContext(true);

export function useForeground() {
  const [active, setActive] = useState(AppState.currentState !== 'background' && AppState.currentState !== 'inactive');
  useEffect(() => {
    const sub = AppState.addEventListener('change', state => setActive(state === 'active'));
    return () => sub.remove();
  }, []);
  return active;
}

export function useMotionEnabled() {
  const active = useContext(MotionEnabled);
  const focused = useIsFocused();
  return active && focused;
}

/** True while this page is in sight, also behind a sheet: a move that has begun there plays on, as in Flutter. */
export function useInSight() {
  const foreground = useForeground();
  const focused = useIsFocused();
  const over = usePathname();
  return foreground && inSight(focused, over);
}

export function useReducedMotion() {
  const [still, setStill] = useState(initialMotion());
  useEffect(() => {
    const sub = AccessibilityInfo.addEventListener('reduceMotionChanged', setStill);
    return () => sub.remove();
  }, []);
  return still;
}
