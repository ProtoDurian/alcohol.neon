let start: number | undefined;
let shown = false;
export const LaunchTimeline = {
  start() {
    start ??= performance.now();
  },
  get elapsedMs() {
    return start === undefined ? 0 : Math.round(performance.now() - start);
  },
  mark(label: string) {
    if (start !== undefined && this.elapsedMs <= 15000) console.info(`neon-perf +${this.elapsedMs} ${label}`);
  },
  todayShown(how: string) {
    if (shown) return;
    shown = true;
    this.mark(`today-shown (${how})`);
  },
};
