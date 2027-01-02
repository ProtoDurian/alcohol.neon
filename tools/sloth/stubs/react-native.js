// react-native-web, plus the few names it leaves out. The app is told it runs on
// Android 9, where it draws Wisp with Skia instead of the Kotlin view.
const web = require('react-native-web');
const Platform = {
  ...web.Platform,
  OS: 'android',
  Version: 28,
  select: o => ('android' in o ? o.android : 'native' in o ? o.native : o.default),
};
const quiet = { get: () => null, getEnforcing: () => new Proxy({}, { get: () => () => null }) };
// A keyboard the renderer opens: keyboard_(height), 0 closes it.
const listeners = new Set();
let high = 0;
const Keyboard = {
  isVisible: () => high > 0,
  metrics: () => (high ? { height: high } : undefined),
  dismiss: () => document.activeElement?.blur(),
  addListener: (name, fn) => {
    const item = { name, fn };
    listeners.add(item);
    return { remove: () => listeners.delete(item) };
  },
};
window.keyboard_ = height => {
  high = height;
  for (const l of [...listeners])
    if (l.name === (height ? 'keyboardDidShow' : 'keyboardDidHide')) l.fn({ endCoordinates: { height }, duration: 0 });
};
const BackHandler = { addEventListener: () => ({ remove() {} }), exitApp() {} };
const names = {
  Platform,
  Keyboard,
  BackHandler,
  TurboModuleRegistry: quiet,
  requireNativeComponent: () => web.View,
  codegenNativeComponent: () => web.View,
};
module.exports = new Proxy(web, { get: (target, key) => names[key] ?? target[key] });
