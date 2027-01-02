import { files } from '../../config/storage';

const listeners = new Set<() => void>();
// Hidden until the phone has said: the rows must not jump up under someone who has sent it away.
let shown = false;
function set(value: boolean) {
  shown = value;
  for (const listener of listeners) listener();
}
/** Today's one-time line "Start on the name. Swipe right for Skip, left for Edit." Read as the app starts. */
export const rowHint = {
  get: () => shown,
  subscribe(listener: () => void) {
    listeners.add(listener);
    return () => void listeners.delete(listener);
  },
  async load() {
    set((await files.read('row_hint').catch(() => null)) !== 'seen');
  },
  async dismiss() {
    if (!shown) return;
    set(false);
    // Else it is gone for this run only.
    await files.write('row_hint', 'seen').catch(() => {});
  },
};
