// Puppet: a tiny 2D character player. Knows nothing about any one character; everything comes from the .puppet file.
// See ../FORMAT.md. The Flutter player (../flutter) runs the same maths.
const bytes = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));

export class Puppet {
  constructor(file) {
    this.file = file;
    this.stage = { ...file.stage };
    this.names = Object.keys(file.params);
    const i16 = s => new Int16Array(bytes(s).buffer),
      u16 = s => new Uint16Array(bytes(s).buffer);
    let v = 0,
      t = 0;
    const made = {};
    this.parts = file.parts.map(p => {
      if (p.like) {
        // the same part again, mirrored left to right about x = mirror
        const s = made[p.like],
          c = p.mirror * 64,
          flip = a => a && a.map((n, i) => (i & 1 ? n : -n));
        const q = {
          ...s,
          xy: s.xy.map((n, i) => (i & 1 ? n : c - n)),
          morphs: s.morphs.map(m => ({ ...m, xy: flip(m.xy) })),
          opacity: p.opacity,
          bones: p.bones ?? s.bones,
          from: v,
        };
        v += q.n;
        t += q.tri.length;
        return (made[p.name] = q);
      }
      const q = {
        n: p.vertices,
        xy: i16(p.xy),
        uv: u16(p.uv),
        tri: u16(p.tri),
        bones: p.bones,
        w: p.weights ? bytes(p.weights) : null,
        opacity: p.opacity,
        tint: p.tint ?? [1, 1, 1],
        from: v,
        morphs: (p.morphs ?? []).map(m => ({ by: m.by, xy: m.xy && i16(m.xy), uv: m.uv && i16(m.uv) })),
      };
      v += p.vertices;
      t += q.tri.length;
      return (made[p.name] = q);
    });
    this.vertices = new Float32Array(v * 5); // x y u v opacity
    this.shade = new Float32Array(v * 3);
    this.indices = new Uint16Array(t);
    this.count = 0;
    for (const q of this.parts) for (let i = 0; i < q.n; i++) this.shade.set(q.tint, (q.from + i) * 3);
  }
  // Keyframes and curves: straight lines for curves, monotone cubic for clips.
  static line(k, x) {
    const n = k.length;
    if (x <= k[0][0]) return k[0][1];
    if (x >= k[n - 1][0]) return k[n - 1][1];
    let i = 0;
    while (x >= k[i + 1][0]) i++;
    return k[i][1] + ((k[i + 1][1] - k[i][1]) * (x - k[i][0])) / (k[i + 1][0] - k[i][0]);
  }
  static ease(k, t) {
    const n = k.length;
    if (t <= k[0][0]) return k[0][1];
    if (t >= k[n - 1][0]) return k[n - 1][1];
    let i = 0;
    while (t >= k[i + 1][0]) i++;
    const sl = j => (j < 0 || j >= n - 1 ? 0 : (k[j + 1][1] - k[j][1]) / (k[j + 1][0] - k[j][0]));
    const tan = j => {
      const a = sl(j - 1),
        b = sl(j);
      return a * b <= 0 ? 0 : (2 * a * b) / (a + b);
    };
    const h = k[i + 1][0] - k[i][0],
      u = (t - k[i][0]) / h,
      u2 = u * u,
      u3 = u2 * u;
    return (
      (2 * u3 - 3 * u2 + 1) * k[i][1] +
      (u3 - 2 * u2 + u) * h * tan(i) +
      (-2 * u3 + 3 * u2) * k[i + 1][1] +
      (u3 - u2) * h * tan(i + 1)
    );
  }
  // Pose of a clip at a time, as { param: value }.
  sample(name, seconds) {
    const c = this.file.clips[name],
      d = c.duration,
      t = c.once ? Math.min(d, Math.max(0, seconds)) : ((seconds % d) + d) % d,
      p = {};
    for (const k in c.tracks) {
      const r = c.tracks[k];
      p[k] =
        (r.keys ? Puppet.ease(r.keys, t) : this.file.params[k].rest) +
        (r.osc ? Puppet.ease(r.osc.amp, t) * Math.sin(2 * Math.PI * r.osc.hz * t + (r.osc.phase ?? 0)) : 0);
    }
    return p;
  }
  // Blend two poses: 0 = a, 1 = b. Use it to cross from one clip to the next.
  mix(a, b, f) {
    const p = {};
    for (const k of this.names) {
      const r = this.file.params[k].rest,
        x = a[k] ?? r;
      p[k] = x + ((b[k] ?? r) - x) * f;
    }
    return p;
  }
  // A driver is a sum of terms; a term is a number times any number of [param] or [param, curve].
  drive(terms, p, start) {
    let s = start;
    if (!terms) return s;
    for (const [k, ...of] of terms) {
      let v = k;
      for (const [name, curve] of of) {
        v *= curve ? Puppet.line(curve, p[name]) : p[name];
        if (!v) break;
      }
      s += v;
    }
    return s;
  }
  // Works out every vertex for a pose. Drawing is a single batch of triangles from one image.
  update(pose = {}) {
    const p = {};
    for (const k of this.names) p[k] = pose[k] ?? this.file.params[k].rest;
    const M = {};
    for (const b of this.file.bones) {
      const r = (this.drive(b.rot, p, 0) * Math.PI) / 180,
        sx = this.drive(b.sx, p, b.sx ? 0 : 1),
        sy = this.drive(b.sy, p, b.sy ? 0 : 1);
      let tx = this.drive(b.tx, p, 0),
        ty = this.drive(b.ty, p, 0);
      for (const f of b.follow ?? []) {
        const w = this.drive(f.by, p, 0);
        if (!w) continue;
        const m = M[f.bone],
          [x, y] = f.point;
        tx += w * (m[0] * x + m[2] * y + m[4] - x);
        ty += w * (m[1] * x + m[3] * y + m[5] - y);
      }
      const c = Math.cos(r),
        s = Math.sin(r),
        A = c * sx,
        B = s * sx,
        C = -s * sy,
        D = c * sy,
        E = b.x + tx - A * b.x - C * b.y,
        F = b.y + ty - B * b.x - D * b.y,
        m = b.parent && M[b.parent];
      M[b.name] = m
        ? [
            m[0] * A + m[2] * B,
            m[1] * A + m[3] * B,
            m[0] * C + m[2] * D,
            m[1] * C + m[3] * D,
            m[0] * E + m[2] * F + m[4],
            m[1] * E + m[3] * F + m[5],
          ]
        : [A, B, C, D, E, F];
    }
    this.matrices = M;
    this.count = 0;
    const V = this.vertices;
    for (const q of this.parts) {
      const o = q.opacity ? Math.min(1, Math.max(0, this.drive(q.opacity, p, 0))) : 1;
      if (o < 0.003) continue;
      const on = [];
      for (const m of q.morphs) {
        const w = this.drive(m.by, p, 0);
        if (w > 1e-4 || w < -1e-4) on.push([w, m]);
      }
      const bones = q.bones.map(n => M[n]),
        nb = bones.length;
      for (let i = 0; i < q.n; i++) {
        let x = q.xy[i * 2],
          y = q.xy[i * 2 + 1],
          u = q.uv[i * 2],
          v = q.uv[i * 2 + 1];
        for (const [w, m] of on) {
          if (m.xy) {
            x += w * m.xy[i * 2];
            y += w * m.xy[i * 2 + 1];
          }
          if (m.uv) {
            u += w * m.uv[i * 2];
            v += w * m.uv[i * 2 + 1];
          }
        }
        x /= 32;
        y /= 32;
        let X = 0,
          Y = 0;
        if (nb === 1) {
          const a = bones[0];
          X = a[0] * x + a[2] * y + a[4];
          Y = a[1] * x + a[3] * y + a[5];
        } else {
          let s = 0;
          for (let b = 0; b < nb; b++) {
            const w = q.w[i * nb + b];
            if (!w) continue;
            const a = bones[b];
            X += w * (a[0] * x + a[2] * y + a[4]);
            Y += w * (a[1] * x + a[3] * y + a[5]);
            s += w;
          }
          X /= s;
          Y /= s;
        }
        const k = (q.from + i) * 5;
        V[k] = X;
        V[k + 1] = Y;
        V[k + 2] = u / 32;
        V[k + 3] = v / 32;
        V[k + 4] = o;
      }
      for (let i = 0; i < q.tri.length; i++) this.indices[this.count + i] = q.tri[i] + q.from;
      this.count += q.tri.length;
    }
    return this;
  }
}

// WebGL drawing. image: anything createImageBitmap accepts.
export async function createPuppet(canvas, file, image) {
  const puppet = new Puppet(file),
    gl = canvas.getContext('webgl', { premultipliedAlpha: true, antialias: true, preserveDrawingBuffer: true });
  if (!gl) throw new Error('WebGL is not available');
  const sh = (t, s) => {
    const o = gl.createShader(t);
    gl.shaderSource(o, s);
    gl.compileShader(o);
    if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(o));
    return o;
  };
  const pr = gl.createProgram();
  gl.attachShader(
    pr,
    sh(
      gl.VERTEX_SHADER,
      'attribute vec4 a;attribute float o;attribute vec3 c;uniform vec4 st;varying vec2 uv;varying vec4 k;void main(){uv=a.zw;k=vec4(c,1.)*o;vec2 p=(a.xy-st.xy)/st.zw;gl_Position=vec4(p.x*2.-1.,1.-p.y*2.,0.,1.);}',
    ),
  );
  // Bicubic sampling keeps small art crisp when enlarged; exact at 1:1.
  gl.attachShader(
    pr,
    sh(
      gl.FRAGMENT_SHADER,
      `precision highp float;varying vec2 uv;varying vec4 k;uniform sampler2D tx;uniform vec2 sz;
vec4 w4(float t){float a=t*t,b=a*t;return vec4(-.5*b+a-.5*t,1.5*b-2.5*a+1.,-1.5*b+2.*a+.5*t,.5*b-.5*a);}
void main(){vec2 p=uv-.5,f=fract(p),b=floor(p)-.5;vec4 x=w4(f.x),y=w4(f.y),c=vec4(0.);
for(int j=0;j<4;j++){float wy=j==0?y.x:j==1?y.y:j==2?y.z:y.w;for(int i=0;i<4;i++){float wx=i==0?x.x:i==1?x.y:i==2?x.z:x.w;c+=texture2D(tx,(b+vec2(float(i),float(j)))/sz)*wx*wy;}}
c=clamp(c,0.,1.);c.rgb=min(c.rgb,c.a);gl_FragColor=c*k;}`,
    ),
  );
  gl.linkProgram(pr);
  gl.useProgram(pr);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  const bmp = await createImageBitmap(image, { premultiplyAlpha: 'premultiply' });
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, bmp);
  for (const [n, v] of [
    ['WRAP_S', gl.CLAMP_TO_EDGE],
    ['WRAP_T', gl.CLAMP_TO_EDGE],
    ['MIN_FILTER', gl.LINEAR],
    ['MAG_FILTER', gl.LINEAR],
  ])
    gl.texParameteri(gl.TEXTURE_2D, gl['TEXTURE_' + n], v);
  gl.uniform2f(gl.getUniformLocation(pr, 'sz'), bmp.width, bmp.height);
  const st = gl.getUniformLocation(pr, 'st'),
    loc = n => {
      const l = gl.getAttribLocation(pr, n);
      gl.enableVertexAttribArray(l);
      return l;
    };
  const cb = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, cb);
  gl.bufferData(gl.ARRAY_BUFFER, puppet.shade, gl.STATIC_DRAW);
  gl.vertexAttribPointer(loc('c'), 3, gl.FLOAT, false, 0, 0);
  const vb = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, vb);
  gl.bufferData(gl.ARRAY_BUFFER, puppet.vertices.byteLength, gl.DYNAMIC_DRAW);
  gl.vertexAttribPointer(loc('a'), 4, gl.FLOAT, false, 20, 0);
  gl.vertexAttribPointer(loc('o'), 1, gl.FLOAT, false, 20, 16);
  const ib = gl.createBuffer();
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, puppet.indices.byteLength, gl.DYNAMIC_DRAW);
  puppet.draw = pose => {
    puppet.update(pose);
    const s = puppet.stage;
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.uniform4f(st, s.x, s.y, s.w, s.h);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, puppet.vertices);
    gl.bufferSubData(gl.ELEMENT_ARRAY_BUFFER, 0, puppet.indices);
    gl.drawElements(gl.TRIANGLES, puppet.count, gl.UNSIGNED_SHORT, 0);
  };
  return puppet;
}
