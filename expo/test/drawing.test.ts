import { expect, test } from 'bun:test';
import { Glob } from 'bun';

// What a phone draws wrong without any error, so it is found here.
const files = await Promise.all(
  [...new Glob('{src,app}/**/*.tsx').scanSync('.')].map(async path => ({ path, text: await Bun.file(path).text() })),
);
const tags = (name: string) =>
  files.flatMap(f =>
    [...f.text.matchAll(new RegExp(`<${name}\\b[^]*?[^=]>`, 'g'))].map(m => ({ path: f.path, tag: m[0] })),
  );

test('a mesh that blends its colours brings its own paint', () => {
  // Skia gives blendMode to the paint too, and "modulate" on nothing is nothing: Wisp was invisible.
  const meshes = tags('Vertices');
  expect(meshes.length).toBeGreaterThan(1);
  for (const { path, tag } of meshes) {
    expect(`${path} ${tag.includes('blendMode=')} ${tag.includes('paint={over}')}`).toBe(`${path} true true`);
  }
});

test('a repeated picture is given its size', () => {
  // absoluteFill alone leaves it as big as its file: the grain filled one corner of the page.
  const repeated = tags('Image').filter(t => t.tag.includes('resizeMode="repeat"'));
  expect(repeated.map(t => t.path)).toEqual(['src/ui/paper.tsx']);
  expect(repeated[0].tag).toMatch(/width: '100%', height: '100%'/);
});

test('page loaders sit below their own header at the same height as Flutter', () => {
  for (const [page, height] of [
    ['inbox/inboxView', 320],
    ['strava/StravaView', 320],
    ['dashboard/OwedView', 240],
    ['habit/HabitEditor', 240],
  ] as const) {
    const source = files.find(f => f.path === `src/features/${page}.tsx`)?.text ?? '';
    expect(source.indexOf('<GlassPage')).toBeGreaterThan(-1);
    const loader = source.match(/<View style=\{\{ height: (\d+) \}\}>\s*<AppLoader \/>/);
    expect(loader?.[1]).toBe(String(height));
    expect(loader?.index).toBeGreaterThan(source.indexOf('<GlassPage'));
  }
  const tag = files.find(f => f.path.endsWith('/TapCompleteView.tsx'))?.text ?? '';
  expect(tag).toContain('width={30} height={30}');
  expect(tag).toContain('strokeWidth={3}');
  expect(tag).not.toContain('<AppLoader');
});
