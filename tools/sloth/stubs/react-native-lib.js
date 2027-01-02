// What packages get: the browser's own platform.
const web = require('react-native-web');
const quiet = { get: () => null, getEnforcing: () => new Proxy({}, { get: () => () => null }) };
const names = {
  TurboModuleRegistry: quiet,
  requireNativeComponent: () => web.View,
  codegenNativeComponent: () => web.View,
};
module.exports = new Proxy(web, { get: (target, key) => names[key] ?? target[key] });
