import * as SplashScreen from 'expo-splash-screen';
import type { LayoutChangeEvent } from 'react-native';

// Hold the native launch picture through router setup, including a cold
// deep link. The navigator itself can mount before its first screen.
void SplashScreen.preventAutoHideAsync();

let first = true;
export function firstScreen({ nativeEvent: { layout } }: LayoutChangeEvent) {
  if (!first || !layout.width || !layout.height) return;
  first = false;
  requestAnimationFrame(() => SplashScreen.hide());
}
