type Key = [number, number];
function ease(keys: Key[], ms: number) {
  if (ms <= keys[0][0]) return keys[0][1];
  if (ms >= keys[keys.length - 1][0]) return keys[keys.length - 1][1];
  let i = 0;
  while (ms >= keys[i + 1][0]) i++;
  const slope = (j: number) =>
    j < 0 || j >= keys.length - 1 ? 0 : (keys[j + 1][1] - keys[j][1]) / (keys[j + 1][0] - keys[j][0]);
  const tangent = (j: number) => {
    const a = slope(j - 1),
      b = slope(j);
    return a * b <= 0 ? 0 : (2 * a * b) / (a + b);
  };
  const h = keys[i + 1][0] - keys[i][0],
    t = (ms - keys[i][0]) / h;
  return (
    (2 * t ** 3 - 3 * t * t + 1) * keys[i][1] +
    (t ** 3 - 2 * t * t + t) * h * tangent(i) +
    (-2 * t ** 3 + 3 * t * t) * keys[i + 1][1] +
    (t ** 3 - t * t) * h * tangent(i + 1)
  );
}
export const wingBeats = [275, 505, 735, 965, 1195];
export function flightAt(ms: number, from: { x: number; y: number }, width: number) {
  const k = width / 376,
    x = from.x / k,
    y = from.y;
  return {
    x:
      k *
      ease(
        [
          [0, x],
          [160, x + 6],
          [700, 186],
          [1000, 190],
          [1300, 200],
        ],
        ms,
      ),
    y: ease(
      [
        [0, y],
        [260, y - 24],
        [700, 272],
        [1000, 178],
        [1300, -230],
      ],
      ms,
    ),
    width:
      k *
      ease(
        [
          [0, 36],
          [160, 40],
          [700, 140],
          [1000, 310],
          [1300, 430],
        ],
        ms,
      ),
    turn: ease(
      [
        [0, 0],
        [160, 0],
        [300, 20],
        [700, 8],
        [1000, -6],
        [1300, -10],
      ],
      ms,
    ),
    flap: ms < 160 ? 1 - (0.76 * ms) / 160 : 0.24 + 0.76 * Math.abs(Math.sin((Math.PI * (ms - 160)) / 230)),
    open: ms >= 160,
  };
}
