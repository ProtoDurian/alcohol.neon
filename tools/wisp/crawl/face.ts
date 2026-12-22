// The seated Wisp's own eyes, mouth and small face moves, set onto the same head in another pose.
type V = [number, number];
export const FACE = ['mouth', 'white', 'iris', 'ink'];
export function face(o: {
  seat: any;
  info: any;
  cells: any;
  joint: any;
  i16: (a: number[]) => string;
  u16: (a: number[]) => string;
}) {
  const { seat, info, cells, joint, i16, u16 } = o,
    C0: V = [228, 118],
    s = info.s / 2,
    a = (info.rot * Math.PI) / 180,
    C = Math.cos(a),
    S = Math.sin(a),
    to: V = [info.to[0] / 2, info.to[1] / 2];
  joint('face', 'head', C0, { rot: [[info.rot]], sx: [[s]], sy: [[s]], tx: [[to[0] - C0[0]]], ty: [[to[1] - C0[1]]] });
  const inv = ([X, Y]: V): V => {
      const dx = X / 2 - to[0],
        dy = Y / 2 - to[1];
      return [C0[0] + (dx * C + dy * S) / s, C0[1] + (-dx * S + dy * C) / s];
    },
    out = (x: number, y: number) => [(x * C - y * S) * s, (x * S + y * C) * s];
  const E1: V = [Math.cos(0.47), -Math.sin(0.47)],
    E2: V = [Math.sin(0.47), Math.cos(0.47)],
    along = ([x, y]: V): V => {
      const dx = x - 262,
        dy = y - 112;
      return [dx * E1[0] + dy * E1[1], dx * E2[0] + dy * E2[1]];
    },
    deep = (p: V) => {
      const [u, v] = along(p),
        r = Math.hypot(u / 118, v / 108),
        n = along([296, 104]);
      return 74 * Math.max(0, 1 - r * r) + 20 * Math.exp(-((u - n[0]) ** 2 + (v - n[1]) ** 2) / 900);
    };
  const bump = (q: V, c: V, x: number, y: number) => {
    const e = Math.exp(-((q[0] - c[0]) ** 2 + (q[1] - c[1]) ** 2) / 200);
    return [x * e, y * e];
  };
  /** Moves for the painted head itself, matching the eyes. p in painting pixels of the pose. */
  const morphs = (p: V[]) => {
    const q = p.map(inv),
      z = q.map(deep);
    return [
      { by: [[1, ['turn']]], xy: i16(z.flatMap(d => out(d * 0.3 * E1[0], d * 0.3 * E1[1]))) },
      { by: [[1, ['nod']]], xy: i16(z.flatMap(d => out(d * 0.2 * E2[0], d * 0.2 * E2[1]))) },
      {
        by: [[1, ['smile']]],
        xy: i16(
          q.flatMap(k => {
            const l = bump(k, info.left, -3, -3.6),
              r = bump(k, info.right, 1.8, -4);
            return out(l[0] + r[0], l[1] + r[1]);
          }),
        ),
      },
    ];
  };
  const parts = () =>
    seat.parts
      .filter((p: any) => /^(mouth|white|iris|lash)/.test(p.name))
      .map((p: any) => {
        const c = p.name.startsWith('lash') ? 'ink' : p.name.replace(/(left|right)$/, ''),
          u = new Uint16Array(new Uint8Array(Buffer.from(p.uv, 'base64')).buffer);
        return {
          ...p,
          bones: ['face'],
          uv: u16(
            [...u].map((v, j) => v / 32 + (j & 1 ? cells[c].ay - seat.cells[c].ay : cells[c].ax - seat.cells[c].ax)),
          ),
        };
      });
  return { morphs, parts, perch: [info.perch[0] / 2, info.perch[1] / 2] as V };
}
