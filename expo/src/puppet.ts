import { toByteArray } from 'base64-js';

// Port of packages/puppet/web/puppet.js. Only the loader decodes the files.
// The UI worklets operate on plain records and reuse the same buffers.
type Keys = number[][];
type Driver = [number, ...[string, Keys?][]][];
type Bone = {
  name: string;
  x: number;
  y: number;
  parent?: string;
  rot?: Driver;
  sx?: Driver;
  sy?: Driver;
  tx?: Driver;
  ty?: Driver;
  follow?: { by: Driver; bone: string; point: number[] }[];
};
type Part = {
  name: string;
  like?: string;
  mirror?: number;
  vertices: number;
  xy: string;
  uv: string;
  tri: string;
  bones: string[];
  weights?: string;
  opacity?: Driver;
  tint?: number[];
  morphs?: { by: Driver; xy?: string; uv?: string }[];
};
type Clip = {
  duration: number;
  once?: boolean;
  tracks: Record<string, { keys?: Keys; osc?: { amp: Keys; hz: number; phase?: number } }>;
};
export type FileData = {
  stage: { x: number; y: number; w: number; h: number };
  params: Record<string, { rest: number }>;
  bones: Bone[];
  parts: Part[];
  clips: Record<string, Clip>;
};

function bytes(encoded: string) {
  return toByteArray(encoded);
}
function signed(encoded: string) {
  return Array.from(new Int16Array(bytes(encoded).buffer));
}
function decode(part: Part, from: number) {
  return {
    name: part.name,
    from,
    n: part.vertices,
    bones: part.bones,
    opacity: part.opacity,
    xy: signed(part.xy),
    uv: Array.from(new Uint16Array(bytes(part.uv).buffer)),
    tri: Array.from(new Uint16Array(bytes(part.tri).buffer)),
    weights: part.weights ? Array.from(bytes(part.weights)) : [],
    tint: part.tint ?? [1, 1, 1],
    morphs: (part.morphs ?? []).map(m => ({
      by: m.by,
      xy: m.xy ? signed(m.xy) : undefined,
      uv: m.uv ? signed(m.uv) : undefined,
    })),
  };
}

export function load(file: FileData, hidden: string[] = []) {
  const made: Record<string, ReturnType<typeof decode>> = {};
  let size = 0,
    capacity = 0;
  const parts = file.parts
    .map(part => {
      let result: ReturnType<typeof decode>;
      if (part.like) {
        const source = made[part.like];
        const mirror = (part.mirror ?? 0) * 64;
        result = {
          ...source,
          name: part.name,
          from: size,
          opacity: part.opacity,
          bones: part.bones ?? source.bones,
          xy: source.xy.map((v, i) => (i % 2 ? v : mirror - v)),
          morphs: source.morphs.map(m => ({ ...m, xy: m.xy?.map((v, i) => (i % 2 ? v : -v)) })),
        };
      } else {
        result = decode(part, size);
      }
      made[part.name] = result;
      size += result.n;
      capacity += result.tri.length;
      return result;
    })
    .filter(p => !hidden.includes(p.name));
  const rest = Object.fromEntries(Object.entries(file.params).map(([name, p]) => [name, p.rest]));
  return {
    parts,
    size,
    capacity,
    names: Object.keys(rest),
    rest,
    bones: file.bones,
    clips: file.clips,
    stage: file.stage,
    resume: 'along' in file.params,
  };
}
type Rig = ReturnType<typeof load>;
export function buffers(rig: Rig) {
  const matrices: Record<string, number[]> = {};
  for (const b of rig.bones) matrices[b.name] = Array(6).fill(0);
  const points = () => Array.from({ length: rig.size }, () => ({ x: 0, y: 0 }));
  return {
    matrices,
    pose: { ...rig.rest },
    held: { ...rig.rest },
    weights: Array(Math.max(...rig.parts.map(p => p.morphs.length), 0)).fill(0),
    vertices: points(),
    textures: points(),
    colors: Array<string>(rig.size).fill('#fff'),
    indices: Array<number>(rig.capacity).fill(0),
    count: 0,
    clip: '',
    time: 0,
    blend: 0,
    stopped: {} as Record<string, number>,
  };
}
type Buffers = ReturnType<typeof buffers>;

function slope(k: Keys, i: number) {
  'worklet';
  return i < 0 || i >= k.length - 1 ? 0 : (k[i + 1][1] - k[i][1]) / (k[i + 1][0] - k[i][0]);
}
function tangent(k: Keys, i: number) {
  'worklet';
  const a = slope(k, i - 1),
    b = slope(k, i);
  return a * b <= 0 ? 0 : (2 * a * b) / (a + b);
}
function interpolate(k: Keys, t: number, cubic: boolean) {
  'worklet';
  if (t <= k[0][0]) return k[0][1];
  if (t >= k[k.length - 1][0]) return k[k.length - 1][1];
  let i = 0;
  while (t >= k[i + 1][0]) i++;
  const h = k[i + 1][0] - k[i][0],
    u = (t - k[i][0]) / h;
  if (!cubic) return k[i][1] + (k[i + 1][1] - k[i][1]) * u;
  const u2 = u * u,
    u3 = u2 * u;
  return (
    (2 * u3 - 3 * u2 + 1) * k[i][1] +
    (u3 - 2 * u2 + u) * h * tangent(k, i) +
    (-2 * u3 + 3 * u2) * k[i + 1][1] +
    (u3 - u2) * h * tangent(k, i + 1)
  );
}
function drive(terms: Driver | undefined, p: Record<string, number>, start = 0) {
  'worklet';
  if (!terms) return start;
  let sum = start;
  for (let i = 0; i < terms.length; i++) {
    const term = terms[i];
    let value = term[0];
    for (let j = 1; j < term.length; j++) {
      const factor = term[j] as [string, Keys?];
      value *= factor[1] ? interpolate(factor[1], p[factor[0]], false) : p[factor[0]];
      if (!value) break;
    }
    sum += value;
  }
  return sum;
}
export function sample(rig: Rig, out: Buffers, name: string, seconds: number, blend = 1) {
  'worklet';
  const clip = rig.clips[name],
    d = clip.duration;
  const t = clip.once ? Math.min(d, Math.max(0, seconds)) : ((seconds % d) + d) % d;
  for (let i = 0; i < rig.names.length; i++) {
    const key = rig.names[i],
      track = clip.tracks[key];
    let value = track?.keys ? interpolate(track.keys, t, true) : rig.rest[key];
    if (track?.osc) {
      const osc = track.osc;
      value += interpolate(osc.amp, t, true) * Math.sin(2 * Math.PI * osc.hz * t + (osc.phase ?? 0));
    }
    if (!track && out.clip && rig.resume) value = out.held[key];
    out.pose[key] = out.held[key] + (value - out.held[key]) * blend;
  }
}
function transformBones(rig: Rig, out: Buffers) {
  'worklet';
  const p = out.pose,
    matrices = out.matrices;
  for (let i = 0; i < rig.bones.length; i++) {
    const b = rig.bones[i],
      r = (drive(b.rot, p) * Math.PI) / 180;
    const sx = drive(b.sx, p, b.sx ? 0 : 1),
      sy = drive(b.sy, p, b.sy ? 0 : 1);
    let tx = drive(b.tx, p),
      ty = drive(b.ty, p);
    if (b.follow)
      for (let j = 0; j < b.follow.length; j++) {
        const f = b.follow[j],
          w = drive(f.by, p);
        if (!w) continue;
        const m = matrices[f.bone],
          x = f.point[0],
          y = f.point[1];
        tx += w * (m[0] * x + m[2] * y + m[4] - x);
        ty += w * (m[1] * x + m[3] * y + m[5] - y);
      }
    const c = Math.cos(r),
      s = Math.sin(r);
    const a = c * sx,
      b1 = s * sx,
      c1 = -s * sy,
      d = c * sy;
    const e = b.x + tx - a * b.x - c1 * b.y,
      f = b.y + ty - b1 * b.x - d * b.y;
    const m = b.parent && matrices[b.parent],
      dst = matrices[b.name];
    dst[0] = m ? m[0] * a + m[2] * b1 : a;
    dst[1] = m ? m[1] * a + m[3] * b1 : b1;
    dst[2] = m ? m[0] * c1 + m[2] * d : c1;
    dst[3] = m ? m[1] * c1 + m[3] * d : d;
    dst[4] = m ? m[0] * e + m[2] * f + m[4] : e;
    dst[5] = m ? m[1] * e + m[3] * f + m[5] : f;
  }
}

export function update(rig: Rig, out: Buffers) {
  'worklet';
  transformBones(rig, out);
  let count = 0;
  for (let j = 0; j < rig.parts.length; j++) {
    const q = rig.parts[j],
      opacity = q.opacity ? Math.min(1, Math.max(0, drive(q.opacity, out.pose))) : 1;
    if (opacity < 0.003) continue;
    for (let k = 0; k < q.morphs.length; k++) out.weights[k] = drive(q.morphs[k].by, out.pose);
    const nb = q.bones.length;
    const tint = q.tint;
    const color =
      opacity === 1 && tint[0] === 1 && tint[1] === 1 && tint[2] === 1
        ? '#fff'
        : 'rgba(' +
          Math.round(tint[0] * 255) +
          ',' +
          Math.round(tint[1] * 255) +
          ',' +
          Math.round(tint[2] * 255) +
          ',' +
          opacity +
          ')';
    for (let i = 0; i < q.n; i++) {
      const offset = i * 2;
      let x = q.xy[offset],
        y = q.xy[offset + 1],
        u = q.uv[offset],
        v = q.uv[offset + 1];
      for (let k = 0; k < q.morphs.length; k++) {
        const w = out.weights[k],
          m = q.morphs[k];
        if (Math.abs(w) <= 1e-4) continue;
        if (m.xy) {
          x += w * m.xy[offset];
          y += w * m.xy[offset + 1];
        }
        if (m.uv) {
          u += w * m.uv[offset];
          v += w * m.uv[offset + 1];
        }
      }
      x /= 32;
      y /= 32;
      let X = 0,
        Y = 0,
        total = 0;
      for (let b = 0; b < nb; b++) {
        const w = nb === 1 ? 1 : q.weights[i * nb + b];
        if (!w) continue;
        const a = out.matrices[q.bones[b]];
        X += w * (a[0] * x + a[2] * y + a[4]);
        Y += w * (a[1] * x + a[3] * y + a[5]);
        total += w;
      }
      const index = q.from + i;
      out.vertices[index].x = X / total;
      out.vertices[index].y = Y / total;
      out.textures[index].x = u / 32;
      out.textures[index].y = v / 32;
      out.colors[index] = color;
    }
    for (let i = 0; i < q.tri.length; i++) out.indices[count++] = q.from + q.tri[i];
  }
  // Skia consumes the entire index array. Pad with degenerate triangles.
  out.indices.fill(0, count);
  out.count = count;
}

// A new frame callback has no previous frame even when the puppet is already moving.
export function frameSeconds(previous: number | null, now: number) {
  'worklet';
  return previous === null ? 0 : Math.max(0, now - previous) / 1000;
}

export function advance(rig: Rig, out: Buffers, clip: string, delta: number, still: boolean) {
  'worklet';
  if (still) {
    out.clip = '';
    for (let i = 0; i < rig.names.length; i++) out.pose[rig.names[i]] = rig.rest[rig.names[i]];
  } else {
    if (out.clip !== clip) {
      if (out.clip && rig.resume) out.stopped[out.clip] = out.time;
      for (let i = 0; i < rig.names.length; i++) out.held[rig.names[i]] = out.pose[rig.names[i]];
      out.blend = out.clip ? 0 : 1;
      out.time = out.clip && rig.resume ? (out.stopped[clip] ?? 0) : 0;
      out.clip = clip;
    }
    out.time += delta;
    out.blend = Math.min(1, out.blend + delta / 0.35);
    const f = out.blend;
    sample(rig, out, clip, out.time, f * f * (3 - 2 * f));
  }
  update(rig, out);
}
