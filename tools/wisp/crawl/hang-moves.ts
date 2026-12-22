// Controls and clips for hanging Wisp. "gait" is one whole hand-over-hand cycle, "along" is how far the branch has slid past.
import { params as seated } from '../live/moves.ts';
const { turn, nod, blink, joy, gazeX, gazeY, smile, mouth } = seated;
type K = [number, number][];
type Track = { keys?: K; osc?: { amp: K; hz: number; phase?: number } };
const P = (label: string, min: number, max: number, rest = 0) => ({ min, max, rest, label });
export const CYCLES = 8,
  STEP = 3.6;
export const params = {
  gait: P('Climb step', 0, 1, 0.53),
  along: P('Branch slides', 0, 1),
  swing: P('Swing', -7, 7),
  head: P('Tilt head', -9, 9),
  turn,
  nod,
  blink,
  joy,
  gazeX,
  gazeY,
  smile,
  mouth,
  breath: P('Breathe', 0, 1),
  sag: P('Sag', 0, 1),
  wing: P('Flap wings', 0, 80),
  flyX: P('Left / right', -300, 300),
  flyY: P('Up / down', -200, 150),
  flyTilt: P('Tilt', -40, 40),
};
export const groups: [string, string[]][] = [
  ['Hang', ['gait', 'along', 'swing']],
  ['Head and face', ['head', 'turn', 'nod', 'blink', 'joy', 'gazeX', 'gazeY', 'smile', 'mouth']],
  ['Body', ['breath', 'sag']],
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
  }),
  flaps = (d: number, ...ts: number[]): Track => ({
    keys: [
      [0, 0],
      ...ts.flatMap(
        t =>
          [
            [t, 0],
            [t + 0.6, 48],
            [t + 1.3, 0],
          ] as K,
      ),
      [d, 0],
    ],
  });
const D = CYCLES * STEP;
export const clips = {
  climb: {
    label: 'Climb along',
    duration: +D.toFixed(3),
    tracks: {
      gait: { keys: Array.from({ length: CYCLES }, (_, i) => even(i * STEP, (i + 1) * STEP - 0.001, 0, 1)).flat() },
      along: { keys: even(0, D - 0.001, 0, 1) },
      breath: wave(0.5, 7 / D, 0, 0.5),
      swing: wave(0.8, 8 / D, 0.6),
      head: wave(1.8, 3 / D, 0.5),
      turn: wave(0.4, 2 / D, 1),
      smile: wave(0.35, 3 / D, 0, 0.45),
      blink: blinks(2.4, 7.1, 11.8, 12.6, 18, 23.5),
      wing: flaps(D, 1, 5.5, 7.2, 13, 19, 20.6, 25),
    },
  },
  swing: {
    label: 'Swing',
    duration: 9.6,
    tracks: {
      gait: keys([0, 0.53]),
      swing: wave(5.2, 1 / 3.2),
      head: wave(3.4, 1 / 3.2, -1),
      breath: wave(0.5, 3 / 9.6, 0, 0.5),
      smile: keys([0, 0.7], [4.8, 1], [9.6, 0.7]),
      blink: keys([0, 0], [2.6, 0], [2.9, 1], [4.3, 1], [4.8, 0], [7.4, 0], [7.56, 1], [7.66, 1], [8, 0], [9.6, 0]),
      turn: wave(0.5, 1 / 9.6),
      wing: flaps(9.6, 1, 2.4, 5.6, 7),
    },
  },
  nap: {
    label: 'Nap',
    duration: 12,
    tracks: {
      gait: keys([0, 0.53]),
      sag: keys([0, 0], [2.6, 1], [9.4, 1], [11.6, 0], [12, 0]),
      head: keys([0, 0], [2.6, 7], [9.2, 7], [11, -3], [12, 0]),
      blink: keys([0, 0], [0.7, 0.45], [1.1, 0.3], [2.2, 1], [9.4, 1], [10.4, 0], [12, 0]),
      breath: wave(0.5, 0.25, 0, 0.5),
      swing: wave(1, 0.25, 1),
      smile: keys([0, 0.2], [2.6, 0.8], [9.4, 0.8], [12, 0.2]),
      wing: flaps(12, 4, 9.6, 10.9 - 0.3),
    },
  },
};
