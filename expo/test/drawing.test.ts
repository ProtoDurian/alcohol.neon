import { expect, test } from 'bun:test';
import { Glob } from 'bun';
import { dark, light } from '../src/theme/tokens';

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

test('a list gives Android no canvas for each picture, and a page no empty one', () => {
  // Each canvas has its first drawing on Android's main thread: Today opened with one for every habit.
  const source = (path: string) => files.find(f => f.path === path)?.text ?? '';
  expect(source('src/ui/art.tsx')).toContain('source={asset}');
  expect(source('src/ui/art.tsx')).not.toMatch(/react-native-skia|react-native-svg/);
  expect(source('src/ui/paper.tsx')).toMatch(/\{loadedGrain && \(\s*<Canvas/);
});

test('a view that only sometimes takes touches stays a view', () => {
  // React Native leaves out a plain View that does nothing. One that starts or stops doing something
  // moves its children, and a canvas that is moved is empty on Android for a moment: the ring of a tick.
  const changing = tags('View').filter(t => /\s(pointerEvents|accessible)=\{[^}]*(\?|&&|!)/.test(t.tag));
  expect(changing.map(t => t.path)).toContain('src/features/dashboard/HabitRow.tsx');
  const stays = /collapsable=\{false\}|overflow: 'hidden'|'no-hide-descendants' : 'yes'|\/>$/;
  const moving = changing.filter(t => !stays.test(t.tag));
  expect(moving.map(t => `${t.path} ${t.tag}`)).toEqual([]);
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
  expect(tag).toContain('<LoadingRing size={30} stroke={3}');
  expect(tag).not.toContain('<AppLoader');
});

test('the sign-in mark keeps the artwork proportions and the Google SVG keeps its own colours', () => {
  const mark = files.find(f => f.path === 'src/ui/mascot.tsx')?.text ?? '';
  expect(mark).toContain('wisp * (522 / 570)');
  expect(mark).toContain('wordmark * (677 / 177)');
  const page = files.find(f => f.path === 'src/ui/SignInView.tsx')?.text ?? '';
  expect(page).toContain("phrase(stakes ? 'Stake it.' : NoStakeWords.tagline, p.ink)");
  expect(page).toContain("phrase('Stick to it.', p.link)");
  expect(page).toMatch(/<SvgUri[^>]*google_g\.svg[^>]*width=\{20\} height=\{20\}/);
});

test('New habit keeps the colours of Flutter, with the see-through part moved from first to last', async () => {
  const dart = await Bun.file('../lib/features/habit/flow_widgets.dart').text();
  for (const [name, { flow, flowMuted }] of Object.entries({ _dark: dark, _light: light })) {
    const ink = dart.split(`${name} = FlowInk._(`)[1].split(');\n')[0];
    const [solid, glass, line, muted, red, gold] = [...ink.matchAll(/Color\(0x(..)(.{6})\)/g)]
      .map(([, a, rgb]) => `#${rgb}${a === 'FF' ? '' : a}`.toLowerCase())
      .slice(name === '_dark' ? 2 : 1);
    expect({ ...flow, muted: flowMuted }).toEqual({ solid, glass, line, muted, red, gold });
  }
  const panel = files.find(f => f.path.endsWith('/PanelHost.tsx'))?.text ?? '';
  expect(panel).toContain("backgroundColor: '#10101855'");
});

test('a section draws no line for a row that is not there', () => {
  // Children.map counts a missing row too: "Add a stake" had a line above it with nothing over that.
  const list = files.find(f => f.path === 'src/ui/list.tsx')?.text ?? '';
  expect(list).toContain('Children.toArray(children).map(');
});
