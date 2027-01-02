import { requireNativeModule } from 'expo';
import { getRandomBytes } from 'expo-crypto';
import { ApiClient } from '../api/client';
import { setTimezoneReader } from '../session/timezone';
import { AppConfig } from './appConfig';
import { setStorage } from './storage';

const native = requireNativeModule<{
  packageName: string;
  timezone: string;
  readPrivate(key: string): string | null;
  writePrivate(key: string, value: string | null): Promise<void>;
}>('PichuAuth');
setStorage({ read: async key => native.readPrivate(key), write: (key, value) => native.writePrivate(key, value) });
ApiClient.randomBytes = getRandomBytes;
setTimezoneReader(() => native.timezone);
let overrides: string | null = null;
try {
  overrides = native.readPrivate('dev_overrides');
} catch {
  /* Use the bundle settings. */
}
AppConfig.initialize(native.packageName, overrides, !__DEV__);
