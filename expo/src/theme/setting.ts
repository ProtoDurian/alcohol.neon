import * as SecureStore from 'expo-secure-store';
import { useSyncExternalStore } from 'react';
import { AppearanceSetting } from './appearance';

const setting = new AppearanceSetting({
  read: () => SecureStore.getItemAsync('appearance.json'),
  save: value => SecureStore.setItemAsync('appearance.json', value),
});
export const loadAppearance = () => setting.load();
export function useAppearance() {
  const mode = useSyncExternalStore(setting.subscribe, setting.get, setting.get);
  return { mode, set: setting.set };
}
