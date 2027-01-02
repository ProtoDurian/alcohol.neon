import * as SplashScreen from 'expo-splash-screen';
import type { LayoutChangeEvent } from 'react-native';

// Hold the native launch picture through router setup, including a cold
// deep link. The navigator itself can mount before its first screen.
void SplashScreen.preventAutoHideAsync();

// It may never hide the app for good: a first page without a size, or none
// at all, must not leave it up.
let limit = setTimeout(show, 10_000);
let first = true;
function show() {
  clearTimeout(limit);
  first = false;
  SplashScreen.hide();
}
/** The app is mounted: its first screen has three seconds. */
export function rootMounted() {
  if (!first) return;
  clearTimeout(limit);
  limit = setTimeout(show, 3000);
}
export function firstScreen({ nativeEvent: { layout } }: LayoutChangeEvent) {
  if (!first || !layout.width || !layout.height) return;
  first = false;
  requestAnimationFrame(show);
}
