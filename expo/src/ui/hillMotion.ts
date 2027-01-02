export function wakePose(
  pose: Record<string, number>,
  care: number,
  idle: number,
  since: number,
  error: boolean,
  still: boolean,
) {
  'worklet';
  const blink = since % 3.7;
  const flap = (at: number) => {
    'worklet';
    const t = (since - at) / 0.7;
    return t > 0 && t < 1 ? 48 * Math.sin(t * Math.PI) : 0;
  };
  const mix = (from: number, to: number) => {
    'worklet';
    return from + (to - from) * care;
  };
  pose.gait = mix(pose.gait, 0.53);
  pose.head = mix(pose.head, -7 + (still ? 0 : 0.8 * Math.sin(2 * Math.PI * idle * 0.2)));
  pose.turn = mix(pose.turn, 0.35);
  pose.gazeY = mix(pose.gazeY, -2.6);
  pose.smile = mix(pose.smile, error ? 0.2 : 1);
  pose.blink = mix(pose.blink, !still && blink > 3.3 ? Math.sin(((blink - 3.3) / 0.4) * Math.PI) : 0);
  pose.wing = mix(pose.wing, still ? 0 : flap(0.2) + flap(1.9));
  pose.breath = mix(pose.breath, 0.5 + 0.5 * Math.sin(2 * Math.PI * (still ? 0 : idle) * 0.24));
}
