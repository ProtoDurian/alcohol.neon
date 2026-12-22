// Renders rig poses with headless Chrome. bun render.ts sheet | check | video
import puppeteer from 'puppeteer-core';
import { $ } from 'bun';
const mode = process.argv[2] ?? 'sheet',
  body = process.env.BODY ?? 'wisp-live'; // BODY=wisp-sit for the painted pose
const server = Bun.serve({
  port: 0,
  hostname: '127.0.0.1',
  fetch: q => {
    const p = new URL(q.url).pathname;
    if (p === '/favicon.ico') return new Response(null, { status: 204 });
    return p === '/'
      ? new Response('<canvas id=c></canvas>', { headers: { 'content-type': 'text/html' } })
      : new Response(Bun.file(p.startsWith('/engine/') ? '../../packages/puppet/web/' + p.slice(8) : '.' + p));
  },
});
const browser = await puppeteer.launch({
  executablePath: process.env.CHROME ?? Bun.which('google-chrome')!,
  args: ['--no-sandbox', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
});
const page = await browser.newPage();
page.on('pageerror', e => console.error('PAGE', e));
page.on('console', m => console.log('page:', m.text()));
await page.goto(`http://127.0.0.1:${server.port}/`);
await page.evaluate(`(async()=>{const {createPuppet}=await import('/engine/puppet.js');const rig=await (await fetch('/out/${body}.puppet.json')).json();
window.c=document.getElementById('c');c.width=c.height=1080;window.w=await createPuppet(c,rig,await (await fetch('/out/${body}.png')).blob());
window.o=document.createElement('canvas');window.x=o.getContext('2d');
window.shot=(pose,size,label,bg)=>{const wide=w.stage.h/w.stage.w;c.width=o.width=size;c.height=o.height=Math.round(size*wide);w.draw(pose);if(bg){const g=x.createLinearGradient(0,0,0,size);g.addColorStop(0,'#dcecf5');g.addColorStop(1,'#f7f1e4');x.fillStyle=g;x.fillRect(0,0,size,size);if(w.file.name==='wisp-crawl'||w.file.name==='wisp-hang'){x.drawImage(c,0,0);return o.toDataURL('image/png').split(',')[1]}
const k=size/w.stage.w,up=w.file.name==='wisp-stand',hop=Math.max(0,(pose.hop||0)-(pose.stand||0)),cx=((up?206:w.file.name==='wisp-live'?252:300)+(pose.moveX||0)-w.stage.x)*k,cy=((up?606:w.file.name==='wisp-live'?553:602)-w.stage.y)*k,r=((up?150:w.file.name==='wisp-cute'?120:w.file.name==='wisp-live'||w.file.name==='wisp-crawl'?230:235)-hop*.9)*k;x.save();x.translate(cx,cy);x.scale(1,.1);const s=x.createRadialGradient(0,0,r*.3,0,0,r);s.addColorStop(0,'rgba(95,70,95,'+(.3-hop*.003)+')');s.addColorStop(1,'rgba(95,70,95,0)');x.fillStyle=s;x.fillRect(-r,-r,2*r,2*r);x.restore();}
x.drawImage(c,0,0);if(label){x.fillStyle='#5b4a4a';x.font='600 '+size*.036+'px sans-serif';x.textAlign='center';x.fillText(label,size/2,size*.07);}return o.toDataURL('image/png').split(',')[1];};})()`);
const shot = async (pose: string, size: number, label = '', bg = true) =>
  Buffer.from((await page.evaluate(`shot(${pose},${size},${JSON.stringify(label)},${bg})`)) as string, 'base64');
const rig = await Bun.file(`out/${body}.puppet.json`).json();
await $`mkdir -p out/tmp`;
if (mode === 'check') {
  await page.evaluate('Object.assign(w.stage,{x:0,y:0,w:570,h:570})');
  await Bun.write('out/rest.png', await shot('{}', 570, '', false));
  console.log('rest pose vs original, per-pixel difference:');
  await $`magick out/rest.png -crop 522x570+0+0 +repage -background white -flatten out/tmp/a.png`;
  await $`magick source/wisp0.webp -background white -flatten out/tmp/b.png`;
  console.log(
    (await $`magick compare -metric MAE out/tmp/a.png out/tmp/b.png out/diff.png`.nothrow().quiet()).stderr.toString(),
  );
  console.log(
    'peak',
    (await $`magick compare -metric PAE out/tmp/a.png out/tmp/b.png null:`.nothrow().quiet()).stderr.toString(),
  );
} else if (mode === 'sheet') {
  const clip = process.argv[3],
    n = 12;
  for (let i = 0; i < n; i++) {
    const t = (rig.clips[clip].duration * i) / n;
    await Bun.write(
      `out/tmp/s${String(i).padStart(2, '0')}.png`,
      await shot(`w.sample('${clip}',${t})`, 420, t.toFixed(2) + 's'),
    );
  }
  await $`magick montage ${[...Array(n).keys()].map(i => `out/tmp/s${String(i).padStart(2, '0')}.png`)} -tile 4x -geometry +2+2 out/${body}-sheet-${clip}.png`;
} else if (mode === 'pose') {
  await Bun.write('out/pose.png', await shot(process.argv[3], 1080));
} else {
  const fps = 30,
    size = 1080,
    clips = process.argv[3] ? [process.argv[3]] : Object.keys(rig.clips);
  for (const clip of clips) {
    const a = rig.clips[clip],
      ff = Bun.spawn(
        [
          'ffmpeg',
          '-y',
          '-loglevel',
          'error',
          '-f',
          'image2pipe',
          '-framerate',
          `${fps}`,
          '-c:v',
          'png',
          '-i',
          '-',
          '-c:v',
          'libx264',
          '-crf',
          '17',
          '-preset',
          'slow',
          '-pix_fmt',
          'yuv420p',
          '-movflags',
          '+faststart',
          `out/${body}-${clip}.mp4`,
        ],
        { stdin: 'pipe', stderr: 'inherit' },
      );
    for (let f = 0; f < a.duration * fps; f++) {
      ff.stdin.write(await shot(`w.sample('${clip}',${f / fps})`, size, a.label));
      await ff.stdin.flush();
    }
    ff.stdin.end();
    if (await ff.exited) throw new Error('ffmpeg failed');
    console.log(clip, 'done');
  }
}
await browser.close();
server.stop(true);
