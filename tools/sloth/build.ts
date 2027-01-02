// bun build.ts <out folder>: one script with the app's components, and its pictures.
import { mkdir } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { join, resolve } from 'node:path';

const out = resolve(process.argv[2] ?? 'out/web');
const expo = resolve(import.meta.dir, '../../expo');
const require = createRequire(join(expo, 'package.json'));
const metro = createRequire(require.resolve('expo/metro-config'));
const Metro = (() => {
  try {
    return metro('metro');
  } catch {
    return metro('@expo/metro/metro');
  }
})();
process.env.NODE_ENV = 'production';
process.env.BABEL_ENV = 'production';
process.chdir(expo);
await mkdir(out, { recursive: true });
const config = await Metro.loadConfig({ config: join(import.meta.dir, 'metro.config.cjs'), cwd: expo });
await Metro.runBuild(config, {
  entry: resolve(import.meta.dir, 'entry.tsx'),
  platform: 'web',
  dev: false,
  minify: false,
  out: join(out, 'app.js'),
  assets: true,
  assetsDest: out,
});
process.exit(0);
