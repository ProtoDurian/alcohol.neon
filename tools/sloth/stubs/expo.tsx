import { View } from 'react-native';

const nothing = () => Object.assign(Promise.resolve(null), { remove() {} });
const phone = {
  packageName: 'cloud.durian.pichu.alcohol.neon.app',
  timezone: 'Asia/Singapore',
  hasMailApp: () => false,
  readPrivate: () => null,
};
export const requireNativeModule = () => new Proxy(phone, { get: (from, key) => Reflect.get(from, key) ?? nothing });
export const requireOptionalNativeModule = () => null;
export const requireNativeView = () => View;
export const registerRootComponent = () => {};
export class NativeModule {}
