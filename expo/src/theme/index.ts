import * as SecureStore from 'expo-secure-store';
import { useSyncExternalStore } from 'react';
import { useColorScheme } from 'react-native';
import { AppearanceSetting, isDark } from './appearance';
import { dark, light } from './tokens';

export type { Appearance } from './appearance';
export * from './tokens';

const setting = new AppearanceSetting({
  read: () => SecureStore.getItemAsync('appearance.json'),
  save: value => SecureStore.setItemAsync('appearance.json', value),
});
export const loadAppearance = () => setting.load();
export function useAppearance() {
  const mode = useSyncExternalStore(setting.subscribe, setting.get, setting.get);
  return { mode, set: setting.set };
}
export function usePaper() {
  const { mode } = useAppearance();
  return isDark(mode, useColorScheme()) ? dark : light;
}
export const useGlass = usePaper;
