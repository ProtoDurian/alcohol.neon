// Bundles the app's own components for a browser. Native-only packages become stubs.
const path = require('node:path');
const expo = path.resolve(__dirname, '../../expo');
// The app to draw: this branch, or another copy of it (EXPO).
const source = process.env.EXPO ? path.resolve(process.env.EXPO) : expo;
const at = name => require.resolve(name, { paths: [expo] });
const { getDefaultConfig } = require(at('expo/metro-config'));
const config = getDefaultConfig(expo);
const stub = name => ({ type: 'sourceFile', filePath: path.join(__dirname, 'stubs', `${name}.tsx`) });
const stubs = {
  'expo-router': 'router',
  'expo-router/js-tabs': 'router',
  'expo-haptics': 'native',
  'expo-secure-store': 'native',
  'expo-notifications': 'native',
  'expo-task-manager': 'native',
  'expo-apple-authentication': 'native',
  'expo-iap': 'native',
  'expo-web-browser': 'native',
  'expo-clipboard': 'native',
  'expo-application': 'native',
  'react-native-nfc-manager': 'native',
  'react-native-purchases': 'native',
  'airwallex-payment-react-native': 'native',
  'expo-blur': 'blur',
  expo: 'expo',
};
config.watchFolders = [path.resolve(__dirname, '../..'), source];
config.resolver.resolverMainFields = ['browser', 'module', 'main'];
const registry = require.resolve('react-native-web/dist/modules/AssetRegistry');
config.transformer.assetRegistryPath = registry;
config.resolver.platforms = ['web', 'android', 'ios'];
config.resolver.nodeModulesPaths = [path.join(expo, 'node_modules'), path.join(__dirname, 'node_modules')];
config.resolver.resolveRequest = (context, name, platform) => {
  const own = context.originModulePath.startsWith(__dirname) && name.match(/^(?:\.\.\/)+expo\/(.*)/);
  if (own)
    return context.resolveRequest({ ...context, preferNativePlatform: false }, path.join(source, own[1]), platform);
  const app = !context.originModulePath.includes('node_modules');
  if (stubs[name] && app) return stub(stubs[name]);
  // One React for the app and for the browser's half.
  if (/^(react|react-dom|scheduler)(\/|$)/.test(name)) return { type: 'sourceFile', filePath: require.resolve(name) };
  if (name === 'react-native-web/dist/cjs/exports/StyleSheet/preprocess.js')
    return { type: 'sourceFile', filePath: path.join(__dirname, 'stubs/preprocess.js') };
  if (name.startsWith('react-native-web/dist/cjs/'))
    return { type: 'sourceFile', filePath: require.resolve(name.replace('/cjs/', '/')) };
  if (name.startsWith('node:') || name === 'fs' || name === 'path' || name === 'buffer') return { type: 'empty' };
  if (name.startsWith('@react-native/assets-registry') || name === 'react-native/Libraries/Image/AssetRegistry')
    return { type: 'sourceFile', filePath: registry };
  const inStub = /stubs\/react-native(-lib)?\.js$/.test(context.originModulePath);
  if (name === 'react-native' || (name === 'react-native-web/dist/index' && !inStub))
    return {
      type: 'sourceFile',
      filePath: path.join(__dirname, app ? 'stubs/react-native.js' : 'stubs/react-native-lib.js'),
    };
  if (name === './JsiSkVerticesFactory') return stub('vertices');
  if (name.includes('modules/setPlatformMethods')) return stub('platform-methods');
  if (name.startsWith('react-native/')) return { type: 'empty' };
  if (name === '../puppet' && /src\/ui\/[^/]+$/.test(context.originModulePath)) return stub('puppet');
  return context.resolveRequest({ ...context, preferNativePlatform: false }, name, platform);
};
module.exports = config;
process.env.SLOTH_TRANSFORMER = config.transformerPath;
config.transformerPath = path.join(__dirname, 'transformer.cjs');
config.cacheVersion = `${config.cacheVersion}-sloth-2`;
