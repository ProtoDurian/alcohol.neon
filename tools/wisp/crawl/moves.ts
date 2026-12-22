// Controls and clips for crawling Wisp. "gait" is one whole step cycle, 0 to 1; "ground" is how far the ground has slid past, 0 to 1.
import { params as seated } from '../live/moves.ts';
const { turn, nod, blink, joy, gazeX, gazeY, smile, mouth } = seated;
type K = [number, number][];
type Track = { keys?: K; osc?: { amp: K; hz: number; phase?: number } };
const P = (label: string, min: number, max: number, rest = 0) => ({ min, max, rest, label });
export const CYCLES = 4,
  STEP = 3.4; // steps per ground loop, seconds per step
export const params = {
  gait: P('Crawl step', 0, 1, 0.53),
  ground: P('Ground slides', 0, 1),
  head: P('Lift / lower head', -10, 9),
  turn,
  nod,
  blink,
  joy,
  gazeX,
  gazeY,
  smile,
  mouth,
  breath: P('Breathe', 0, 1),
  low: P('Flop down', 0, 1),
  wing: P('Flap wings', 0, 80),
  flyX: P('Left / right', -300, 200),
  flyY: P('Up / down', -120, 200),
  flyTilt: P('Tilt', -40, 40),
};
export const groups: [string, string[]][] = [
  ['Crawl', ['gait', 'ground']],
  ['Head and face', ['head', 'turn', 'nod', 'blink', 'joy', 'gazeX', 'gazeY', 'smile', 'mouth']],
  ['Body', ['breath', 'low']],
  ['Butterfly', ['wing', 'flyX', 'flyY', 'flyTilt']],
];
const keys = (...k: K): Track => ({ keys: k }),
  wave = (amp: number, hz: number, phase = 0, base = 0): Track => ({
    keys: [[0, base]],
    osc: { amp: [[0, amp]], hz, phase },
  });
const even = (t0: number, t1: number, a: number, b: number): K => [
  [t0, a],
  [t0 + 0.02, a + ((b - a) * 0.02) / (t1 - t0)],
  [t1 - 0.02, b - ((b - a) * 0.02) / (t1 - t0)],
  [t1, b],
];
const blinks = (...ts: number[]): Track => ({
  keys: ts.flatMap(
    t =>
      [
        [t, 0],
        [t + 0.16, 1],
        [t + 0.26, 1],
        [t + 0.6, 0],
      ] as K,
  ),
});
const D = CYCLES * STEP;
export const clips = {
  crawl: {
    label: 'Crawl',
    duration: +D.toFixed(3),
    tracks: {
      gait: { keys: Array.from({ length: CYCLES }, (_, i) => even(i * STEP, (i + 1) * STEP - 0.001, 0, 1)).flat() },
      ground: { keys: even(0, D - 0.001, 0, 1) },
      breath: wave(0.5, 4 / D, 0, 0.5),
      smile: wave(0.35, 1 / D, 0, 0.4),
      turn: wave(0.3, 1 / D, 1),
      blink: blinks(2.2, 6.6, 11.4),
      head: wave(1.6, 1 / D, 0.5),
      wing: keys([0, 0], [1, 0], [1.7, 50], [2.4, 0], [5.8, 0], [6.4, 42], [7, 0], [7.5, 38], [8.2, 0], [D, 0]),
    },
  },
  rest: {
    label: 'Look around',
    duration: 9,
    tracks: {
      gait: keys([0, 0.53]),
      breath: wave(0.5, 2 / 9, 0, 0.5),
      head: keys([0, 0], [1.8, -8], [3.8, -8], [5.4, 6], [7.2, 6], [9, 0]),
      turn: keys([0, 0], [1.8, 0.8], [3.8, 0.8], [5.4, -0.8], [7.2, -0.8], [9, 0]),
      blink: blinks(1.2, 4.3, 7.4),
      smile: keys([0, 0.2], [2.4, 1], [3.8, 0.9], [5.4, 0.2], [9, 0.2]),
      wing: keys([0, 0], [2, 0], [2.6, 55], [3.3, 0], [6, 0], [6.6, 45], [7.3, 0], [9, 0]),
    },
  },
  nap: {
    label: 'Nap',
    duration: 10,
    tracks: {
      gait: keys([0, 0.53]),
      low: keys([0, 0], [2, 1], [7.8, 1], [9.6, 0], [10, 0]),
      head: keys([0, 0], [2.2, 6], [7.6, 6], [9.2, -4], [10, 0]),
      blink: keys([0, 0], [0.6, 0.45], [1, 0.3], [1.9, 1], [7.8, 1], [8.8, 0], [10, 0]),
      breath: wave(0.5, 0.3, 0, 0.5),
      smile: keys([0, 0.2], [2.4, 0.8], [7.6, 0.8], [10, 0.2]),
      wing: keys([0, 0], [3, 0], [3.9, 40], [4.8, 0], [8, 0], [8.5, 60], [9.2, 0], [10, 0]),
    },
  },
};
