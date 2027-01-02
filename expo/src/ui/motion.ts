import { useIsFocused } from 'expo-router';
import { createContext, useContext, useEffect, useState } from 'react';
import { AccessibilityInfo, AppState } from 'react-native';
import { useReducedMotion as initialMotion } from 'react-native-reanimated';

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

export function useReducedMotion() {
  const [still, setStill] = useState(initialMotion());
  useEffect(() => {
    const sub = AccessibilityInfo.addEventListener('reduceMotionChanged', setStill);
    return () => sub.remove();
  }, []);
  return still;
}
