// bun shoot.ts <web folder> <out folder> [scene,scene] [light|dark]: pictures and boxes of each scene.
import { mkdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import puppeteer, { type Page } from 'puppeteer-core';
import { type Act, type Scene, scenes } from './scenes';

const [web, out, only, mode] = process.argv.slice(2);
const wanted = scenes.filter(
  s =>
    !only ||
    only === 'all' ||
    only.split(',').some(n => s.name === n || (n.endsWith('*') && s.name.startsWith(n.slice(0, -1)))),
);
const jobs = wanted.flatMap(s => (mode ? [mode] : ['light', 'dark']).map(look => ({ s, look })));
// Pages that share a browser wait for each other's frames, so each job is a process of its own.
if (jobs.length > 1) {
  let bad = 0;
  await Promise.all(
    Array.from({ length: Number(process.env.JOBS ?? 8) }, async () => {
      for (let job = jobs.shift(); job; job = jobs.shift()) {
        const run = Bun.spawn(['timeout', '300', process.execPath, import.meta.path, web, out, job.s.name, job.look], {
          stdout: 'inherit',
          stderr: 'inherit',
        });
        if (await run.exited) {
          bad++;
          console.log(job.s.name, job.look, 'FAILED');
        }
      }
    }),
  );
  process.exit(bad ? 1 : 0);
}
const [{ s: scene, look }] = jobs;
const expo = resolve(import.meta.dir, '../../expo');
const fonts = process.env.ROBOTO ?? '';
const face = (family: string, file: string, weight: string) =>
  `@font-face{font-family:'${family}';src:url('${file}');font-weight:${weight}}`;
const html = `<!doctype html><meta name=viewport content="width=device-width"><style>
${face('Gaegu-Bold', '/assets/assets/Gaegu-Bold.ttf', '100 900')}
${face('GoogleSans-Medium', '/assets/assets/GoogleSans-Medium.ttf', '100 900')}
${['Regular 400', 'Medium 500', 'Bold 700', 'Black 900'].map(w => face('Roboto', `/roboto/Roboto-${w.split(' ')[0]}.ttf`, w.split(' ')[1])).join('')}
input:focus{outline:none}html,body,#root{height:100%;margin:0;overflow:hidden}#root{display:flex;flex-direction:column}
*{scrollbar-width:none;caret-color:transparent!important}</style><div id=root></div><script src=/app.js></script>`;
const server = Bun.serve({
  port: 0,
  hostname: '127.0.0.1',
  async fetch(request) {
    const url = new URL(request.url);
    const path = decodeURIComponent(url.pathname);
    if (path === '/favicon.ico') return new Response(null, { status: 204 });
    if (path === '/') return new Response(html, { headers: { 'content-type': 'text/html' } });
    if (process.env.PROBE) console.log('GET', path, url.search);
    const inside = path.startsWith('/roboto/')
      ? join(fonts, path.slice(8))
      : path.startsWith('/canvaskit/')
        ? join(expo, 'node_modules/canvaskit-wasm/bin/full', path.slice(11))
        : path === '/app.js'
          ? join(resolve(web), 'app.js')
          : join(
              expo,
              url.searchParams.get('unstable_path') ??
                path.replace(/^.*\/expo\/assets|^\/assets/, m => (m === '/assets' ? '' : '/assets')),
            );
    for (const file of [inside, inside.replace('/bin/full/', '/bin/')])
      if (await Bun.file(file).exists()) return new Response(Bun.file(file));
    console.log('404', path);
    return new Response(null, { status: 404 });
  },
});
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? Bun.which('google-chrome') ?? '',
  env: { ...process.env, TZ: 'Asia/Singapore' },
  args: [
    '--no-sandbox',
    '--use-angle=swiftshader',
    '--enable-unsafe-swiftshader',
    '--hide-scrollbars',
    // Painted by the software GPU, a part of a page with many layers stays out of the picture.
    '--disable-gpu-rasterization',
  ],
});
const frame = 1000 / 60;
async function shoot(page: Page, scene: Scene, dark: boolean) {
  const folder = join(resolve(out), `${scene.name}-${dark ? 'dark' : 'light'}`);
  await mkdir(folder, { recursive: true });
  const cdp = await page.createCDPSession();
  await cdp.send('Emulation.setSafeAreaInsetsOverride' as never, { insets: { top: 40, bottom: 24 } } as never);
  await page.emulateMediaFeatures([
    { name: 'prefers-color-scheme', value: dark ? 'dark' : 'light' },
    { name: 'prefers-reduced-motion', value: scene.reduce ? 'reduce' : 'no-preference' },
  ]);
  await page.goto(`http://127.0.0.1:${server.port}/`);
  // Puppeteer's own wait would use the stopped clock of the page.
  while (!(await page.evaluate('!!window.ready'))) await Bun.sleep(50);
  await page.evaluate(
    `document.fonts.ready.then(()=>Promise.all([...document.fonts].map(f=>f.load()))).then(()=>open_(${JSON.stringify(scene)}))`,
  );
  await page.evaluate('settle()');
  const boxes: Record<string, unknown> = {};
  const words: Record<string, unknown> = {};
  const acts = [...scene.do];
  let frames = 0;
  for (const time of scene.times) {
    for (;;) {
      while (acts.length && acts[0].at <= frames * frame + 0.5) {
        const { act, to } = acts.shift() as Act;
        if (act === 'type-habit' && to) {
          await page.type('input', to);
          await page.evaluate('settle()');
          continue;
        }
        const place = (await page.evaluate(`act_(${JSON.stringify(act)}, ${JSON.stringify(to)})`)) as
          | { x: number; y: number }
          | undefined;
        if (place) await page.mouse.click(place.x, place.y);
        await page.evaluate('settle()');
      }
      if (frames * frame >= time - 0.5) break;
      await page.evaluate(`frame(${frame})`);
      frames++;
    }
    boxes[time] = await page.evaluate('boxes_()');
    if (process.env.SLOTH_WORDS === '1') {
      words[time] = await page.evaluate(() => {
        const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        const rows = [];
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
          const parent = node.parentElement;
          if (!parent || !node.textContent?.trim()) continue;
          const range = document.createRange();
          range.selectNodeContents(node);
          const { x, y, width: w, height: h } = range.getBoundingClientRect();
          if (!w || !h || y >= innerHeight || y + h <= 0) continue;
          const style = getComputedStyle(parent);
          const lines = new Set([...range.getClientRects()].map(r => Math.round(r.y))).size;
          rows.push({
            text: node.textContent,
            x,
            y,
            w,
            h,
            lines,
            color: style.color,
          });
        }
        return rows;
      });
    }
    await page.screenshot({ path: join(folder, `${time}.png`) as `${string}.png` });
  }
  if (process.env.PROBE) console.log(JSON.stringify(await page.evaluate(process.env.PROBE)));
  await Bun.write(join(folder, 'boxes.json'), JSON.stringify(boxes, null, 1));
  if (process.env.SLOTH_WORDS === '1') await Bun.write(join(folder, 'words.json'), JSON.stringify(words));
  console.log(scene.name, dark ? 'dark' : 'light', 'done');
}
const page = await browser.newPage();
await page.setViewport({ width: 412, height: 915, deviceScaleFactor: 2.625 });
page.on('pageerror', e => console.error(scene.name, 'PAGE', (e as Error).stack?.slice(0, 900)));
page.on('console', m => {
  if (['error', 'warn'].includes(m.type()) && !m.text().includes('GL Driver'))
    console.log(scene.name, m.text().slice(0, 1500));
});
await page.evaluateOnNewDocument(await Bun.file(join(import.meta.dir, 'clock.js')).text());
let bad = 0;
const probe = process.env.EVAL;
try {
  await shoot(page, scene, look === 'dark');
} catch (error) {
  bad = 1;
  console.error(scene.name, 'FAILED', String(error));
}
if (probe) console.log(await page.evaluate(probe));
await browser.close();
server.stop(true);
process.exit(bad);
