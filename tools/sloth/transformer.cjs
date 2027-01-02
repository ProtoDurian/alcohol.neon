// The app's own code is compiled as for Android, so `Platform.OS` and the names it
// takes from react-native stay its own. Packages are compiled for the browser.
const path = require('node:path');
const expo = path.resolve(__dirname, '../../expo');
const { createRequire } = require('node:module');
const from = createRequire(createRequire(path.join(expo, 'package.json')).resolve('expo/metro-config'));
const real = require(process.env.SLOTH_TRANSFORMER || from.resolve('./transform-worker/transform-worker.js'));
const app = file => /(^|\/)expo\/(src|app)\/[^]*\.tsx?$/.test(file) && !file.includes('node_modules');
module.exports = {
  ...real,
  transform: (config, root, file, data, options) =>
    real.transform(
      config,
      root,
      file,
      data,
      app(path.resolve(root, file)) ? { ...options, platform: 'android' } : options,
    ),
};
