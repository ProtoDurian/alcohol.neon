// bun sheet.ts <folder> <scene-look,…|all> [width]: one picture with every moment of a scene, a row per side.
// <folder> holds before/, now/ and flutter/, each as the renderers write them.
import { existsSync, readdirSync } from 'node:fs';
import { mkdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import puppeteer from 'puppeteer-core';

const root = resolve(process.argv[2]);
const wide = Number(process.argv[4] ?? 206);
const sides = ['before', 'now', 'flutter'];
const names = { before: 'Expo before', now: 'Expo now', flutter: 'Flutter' } as Record<string, string>;
const only = process.argv[3]?.split(',') ?? ['all'];
const scenes = [...new Set(sides.flatMap(s => (existsSync(join(root, s)) ? readdirSync(join(root, s)) : [])))].filter(
  n => only.includes('all') || only.some(o => n === o || (o.endsWith('*') && n.startsWith(o.slice(0, -1)))),
);
await mkdir(join(root, 'sheets'), { recursive: true });
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME,
  args: ['--no-sandbox', '--allow-file-access-from-files'],
});
const page = await browser.newPage();
for (const name of scenes) {
  const rows = sides.filter(s => existsSync(join(root, s, name)));
  const times = [
    ...new Set(
      rows.flatMap(s =>
        readdirSync(join(root, s, name))
          .filter(f => f.endsWith('.png'))
          .map(f => parseInt(f, 10)),
      ),
    ),
  ].sort((a, b) => a - b);
  // A long scene is cut in two, so its pictures stay big enough to read.
  const most = 8;
  const blocks = Array.from({ length: Math.ceil(times.length / most) }, (_, i) =>
    times.slice(i * most, i * most + most),
  );
  const html = `<style>body{margin:0;padding:12px;font:14px Roboto,sans-serif;background:#888;display:inline-block}td{padding:3px;text-align:center}img{width:${wide}px;display:block}th{writing-mode:vertical-rl;transform:rotate(180deg)}</style>
<b>${name}</b>${blocks
    .map(
      block =>
        `<table><tr><td></td>${block.map(t => `<td>${t} ms</td>`).join('')}</tr>${rows
          .map(
            s =>
              `<tr><th>${names[s]}</th>${block.map(t => `<td><img src="file://${join(root, s, name, `${t}.png`)}"></td>`).join('')}</tr>`,
          )
          .join('')}</table>`,
    )
    .join('')}`;
  const file = join(root, 'sheets', `${name}.html`);
  await Bun.write(file, html);
  await page.goto(`file://${file}`, { waitUntil: 'load' });
  await page.setViewport({ width: 90 + Math.min(most, times.length) * (wide + 8), height: 800 });
  await page.screenshot({ path: join(root, 'sheets', `${name}.png`) as `${string}.png`, fullPage: true });
  await Bun.file(file).delete();
}
await browser.close();
