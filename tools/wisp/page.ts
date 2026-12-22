// Builds site/: the player page, the shared engine, and Wisp's files. bun player.ts ["note shown at the top"] [first clip]
import { $ } from 'bun';
import { groups as list } from './live/moves.ts';
import { groups as crawlGroups } from './crawl/moves.ts';
import { groups as hangGroups } from './crawl/hang-moves.ts';

await $`mkdir -p site`;
const files = [
  'out/wisp-live.puppet.json',
  'out/wisp-live.webp',
  'out/wisp-crawl.puppet.json',
  'out/wisp-crawl.webp',
  'out/wisp-hang.puppet.json',
  'out/wisp-hang.webp',
  '../../packages/puppet/web/puppet.js',
];
// Every version gets its own file names, so a page can never pair a new picture with old data while a publish spreads.
const tag = async (...f: string[]) =>
    Bun.hash(
      (await Promise.all(f.map(async x => Buffer.from(await Bun.file(x).arrayBuffer()).toString('base64')))).join('|'),
    ).toString(36),
  v = await tag(...files),
  names: Record<string, string> = {};
for (const n of ['wisp-live', 'wisp-crawl', 'wisp-hang']) {
  names[n] = n + '.' + (await tag(`out/${n}.puppet.json`, `out/${n}.webp`));
  await $`cp out/${n}.puppet.json site/${names[n]}.json`;
  await $`cp out/${n}.webp site/${names[n]}.webp`;
}
const engine = 'puppet.' + (await tag('../../packages/puppet/web/puppet.js')) + '.js';
await $`cp ../../packages/puppet/web/puppet.js site/${engine}`;
const note = process.argv[2] ?? '',
  first = process.argv[3] ?? 'idle';
const groups = { 'wisp-live': list, 'wisp-crawl': crawlGroups, 'wisp-hang': hangGroups };

const css = `:root{color-scheme:light}*{box-sizing:border-box}body{margin:0;font:16px/1.45 system-ui,sans-serif;color:#4c3d3d;background:linear-gradient(#dcecf5,#f7f1e4) fixed;min-height:100vh}
main{max-width:1120px;margin:auto;padding:16px;display:flex;flex-wrap:wrap;gap:20px;align-items:flex-start}.stage{flex:1 1 460px;min-width:0;position:sticky;top:0;text-align:center}canvas{width:min(100%,92vh);aspect-ratio:1;max-width:100%}
.panel{flex:1 1 320px;background:#fffc;border-radius:18px;padding:16px}h1{font-size:20px;margin:0 0 4px}p{margin:0 0 12px;font-size:15px}.row{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:12px}
button{font:inherit;padding:10px 14px;border:0;border-radius:12px;background:#fff;color:inherit;cursor:pointer}button[aria-pressed=true]{background:#2f6f9f;color:#fff}button:focus-visible,summary:focus-visible{outline:3px solid #2f6f9f}
details{border-top:1px solid #0001;padding:4px 0}summary{padding:8px 0;cursor:pointer;font-weight:600}label{display:grid;grid-template-columns:140px 1fr;align-items:center;gap:8px;padding:4px 0;font-size:14px}input{width:100%;accent-color:#2f6f9f}
@media(max-width:800px){main{padding:8px;gap:8px}.stage{flex-basis:100%;z-index:1;background:linear-gradient(#dcecf5,#e9edeb)}canvas{width:auto;max-width:100%;height:auto;max-height:44vh}}`;

const script = `import {createPuppet} from './${engine}';
const names=${JSON.stringify(names)},pause=ms=>new Promise(r=>setTimeout(r,ms));
const get=async(u,type)=>{for(let i=0;i<8;i++){const r=await fetch(u,i?{cache:'reload'}:{}).catch(()=>null);if(r&&r.ok&&(r.headers.get('content-type')||'').includes(type))return r;await pause(700*(i+1))}throw new Error('could not load '+u)};
const el=id=>document.getElementById(id),groups=${JSON.stringify(groups)},still=matchMedia('(prefers-reduced-motion: reduce)').matches,now=()=>performance.now();
const button=(t,f,to)=>{const b=document.createElement('button');b.textContent=t;b.onclick=f;el(to).append(b);return b};
let on=0,first=${JSON.stringify(first)};
async function load(name){
  const my=++on,old=el('c'),c=old.cloneNode();old.replaceWith(c);el('clips').textContent='';el('groups').textContent='';
  for(const b of el('body').children)b.setAttribute('aria-pressed',String(b.dataset.n===name));
  const file=await (await get(names[name]+'.json','json')).json(),w=await createPuppet(c,file,await (await get(names[name]+'.webp','webp')).blob()),P=file.params,st=file.stage;if(my!==on)return;c.height=Math.round(c.width*st.h/st.w);c.style.aspectRatio=st.w+'/'+st.h;c.style.maskImage=name==='wisp-hang'?'linear-gradient(90deg,transparent,#000 7%,#000 93%,transparent)':'';window.wisp=w;
  let clip=still?null:first in file.clips?first:Object.keys(file.clips)[0],t0=now(),pose={},from=null,f0=0;first='';const inputs={},btn={};
  const mark=()=>{for(const k in btn)btn[k].setAttribute('aria-pressed',String(k===(clip??'')))},show=p=>{for(const k in inputs)inputs[k].value=p[k]??P[k].rest};
  const go=k=>{from={...pose};f0=now();clip=k;t0=now();mark()};
  for(const k in file.clips)btn[k]=button(file.clips[k].label,()=>go(k),'clips');
  btn.reset=button('Reset pose',()=>{clip=null;from=null;pose={};mark();show(pose);w.draw(pose)},'clips');
  for(const [g,ks] of groups[name]){const d=document.createElement('details');d.innerHTML='<summary>'+g+'</summary>';
    for(const k of ks){const q=P[k],l=document.createElement('label'),i=inputs[k]=document.createElement('input');i.type='range';i.min=q.min;i.max=q.max;i.step=(q.max-q.min)/400;l.append(q.label,i);
      i.oninput=()=>{if(clip){clip=null;from=null;mark()}pose[k]=+i.value;w.draw(pose)};d.append(l)}
    el('groups').append(d)}
  mark();show(pose);w.draw(pose);
  (function tick(){if(my!==on)return;if(clip){let p=w.sample(clip,(now()-t0)/1000);const f=(now()-f0)/350;if(from&&f<1)p=w.mix(from,p,f*f*(3-2*f));else from=null;pose=p;w.draw(p);show(p)}requestAnimationFrame(tick)})();
}
for(const [n,t] of [["wisp-hang","Hanging"],["wisp-crawl","Crawling"],["wisp-live","Sitting"]])button(t,()=>load(n),"body").dataset.n=n;
load("wisp-hang");`;

await Bun.write(
  'site/index.html',
  `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Wisp</title><style>${css}</style>
<main><div class="stage"><canvas id="c" width="1200" height="1200" role="img" aria-label="Wisp the sloth with a blue butterfly"></canvas></div>
<div class="panel"><h1>Wisp</h1>${note ? `<p><b>${note}</b></p>` : ''}<div class="row" id="body"></div><p>Tap an animation. Or open a group and pose Wisp by hand.</p><div class="row" id="clips"></div><div id="groups"></div></div></main>
<script type="module">${script}</script></html>`,
);
console.log('site ready', v);
