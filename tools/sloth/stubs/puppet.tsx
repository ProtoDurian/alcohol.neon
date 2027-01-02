// The app's own player, with a note of what each puppet plays.
import * as real from '../../../expo/src/puppet';

export * from '../../../expo/src/puppet';
type Rig = Parameters<typeof real.advance>[0];
type Out = ReturnType<typeof real.buffers>;
const poses: Record<string, string> = { dream: 'sitting', rest: 'crawling', climb: 'hanging' };
const note = (rig: Rig, out: Out, clip: string, time: number) => {
  const w = globalThis as unknown as { puppets?: Map<object, object> };
  w.puppets ??= new Map();
  const pose = Object.keys(poses).find(name => name in rig.clips) ?? '';
  w.puppets.set(out, {
    pose: poses[pose],
    clip,
    time: time % (rig.clips[clip]?.duration ?? 1),
    controls: { ...out.pose },
    at: performance.now(),
  });
};
export function advance(...args: Parameters<typeof real.advance>) {
  real.advance(...args);
  note(args[0], args[1], args[2], args[1].time);
}
export function sample(...args: Parameters<typeof real.sample>) {
  real.sample(...args);
  note(args[0], args[1], args[2], args[3]);
}
