import { useIsFocused, usePathname } from 'expo-router';
import { createContext, useContext, useEffect, useState } from 'react';
import { AccessibilityInfo, AppState, Keyboard, Platform } from 'react-native';
import { useReducedMotion as initialMotion } from 'react-native-reanimated';
import { inSight } from './landing';

export const MotionEnabled = createContext(true);

export function useKeyboardHeight() {
  const [height, setHeight] = useState(0);
  useEffect(() => {
    const show = Keyboard.addListener(Platform.OS === 'ios' ? 'keyboardWillShow' : 'keyboardDidShow', event =>
      setHeight(event.endCoordinates.height),
    );
    const hide = Keyboard.addListener(Platform.OS === 'ios' ? 'keyboardWillHide' : 'keyboardDidHide', () =>
      setHeight(0),
    );
    return () => {
      show.remove();
      hide.remove();
    };
  }, []);
  return height;
}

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
