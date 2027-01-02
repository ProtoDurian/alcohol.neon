import { requireNativeModule } from 'expo';
import { AppConfig } from './appConfig';
import { setStorage } from './storage';

const native = requireNativeModule<{
  packageName: string;
  readPrivate(key: string): string | null;
  writePrivate(key: string, value: string | null): Promise<void>;
}>('PichuAuth');
setStorage({ read: async key => native.readPrivate(key), write: (key, value) => native.writePrivate(key, value) });
AppConfig.initialize(native.packageName, native.readPrivate('dev_overrides'), !__DEV__);
