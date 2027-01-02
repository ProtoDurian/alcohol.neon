// Runs before the page: time moves only when the renderer says so.
(() => {
  const say = console.error;
  console.error = (...args) => say(...args.map(a => (a instanceof Error ? a.stack : a)));
})();
(() => {
  const real = {
    setTimeout: window.setTimeout.bind(window),
    fetch: window.fetch?.bind(window),
    frame: window.requestAnimationFrame.bind(window),
  };
  const zero = Date.UTC(2026, 11, 23, 2, 0, 0); // Wednesday 10:00 in Singapore
  let now = 0;
  let id = 0;
  const timers = new Map();
  let frames = new Map();
  const timer = (fn, ms, every, args) => {
    timers.set(++id, { at: now + Math.max(0, +ms || 0), fn, every, args });
    return id;
  };
  window.setTimeout = (fn, ms, ...args) => timer(fn, ms, null, args);
  window.setInterval = (fn, ms, ...args) => timer(fn, ms, Math.max(1, +ms || 0), args);
  window.clearTimeout = window.clearInterval = key => void timers.delete(key);
  window.requestAnimationFrame = fn => {
    frames.set(++id, fn);
    return id;
  };
  window.cancelAnimationFrame = key => void frames.delete(key);
  performance.now = () => now;
  const RealDate = Date;
  window.Date = class extends RealDate {
    constructor(...args) {
      args.length ? super(...args) : super(zero + now);
    }
    static now() {
      return zero + now;
    }
  };
  let waiting = 0;
  const count = promise => {
    waiting++;
    const done = () => waiting--;
    promise.then(done, done);
    return promise;
  };
  window.fetch = (...args) => window.answer?.(...args) ?? count(real.fetch(...args));
  const src = Object.getOwnPropertyDescriptor(HTMLImageElement.prototype, 'src');
  Object.defineProperty(HTMLImageElement.prototype, 'src', {
    ...src,
    set(value) {
      count(
        new Promise(done => {
          this.addEventListener('load', done, { once: true });
          this.addEventListener('error', done, { once: true });
        }),
      );
      src.set.call(this, value);
    },
  });
  // A real frame of the browser, so sizes are measured, then what was asked for "at once".
  const turn = () => new Promise(done => real.frame(() => real.setTimeout(done, 0)));
  const now0 = async () => {
    let ran = false;
    for (const [key, t] of [...timers])
      if (!t.every && t.at <= now && timers.delete(key)) {
        ran = true;
        t.fn(...t.args);
        await null;
      }
    return ran;
  };
  window.settle = async (least = 2) => {
    for (let quiet = 0, tries = 0; quiet < least && tries < 2000; tries++) {
      await turn();
      quiet = (await now0()) || waiting ? 0 : quiet + 1;
    }
  };
  const css = () => {
    for (const a of document.getAnimations()) {
      if (a.slothAt === undefined) {
        a.pause();
        a.slothAt = now;
      }
      const end = a.effect?.getComputedTiming().endTime ?? 0;
      const at = now - a.slothAt;
      if (at >= end) a.finish();
      else a.currentTime = at;
    }
  };
  // One frame: timers that are due, then the frame callbacks, then React.
  window.frame = async ms => {
    const end = now + ms;
    for (;;) {
      let first = null;
      for (const [key, t] of timers) if (t.at <= end && (!first || t.at < first[1].at)) first = [key, t];
      if (!first) break;
      const [key, t] = first;
      now = Math.max(now, t.at);
      if (t.every) t.at += t.every;
      else timers.delete(key);
      t.fn(...t.args);
      await null;
    }
    now = end;
    const due = frames;
    frames = new Map();
    for (const fn of due.values()) fn(now);
    await window.settle(1);
    css();
  };
  window.clockNow = () => now;
})();
