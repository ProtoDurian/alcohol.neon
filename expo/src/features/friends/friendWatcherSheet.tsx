// STUB S3

import type { Result } from '../../core/problem';
import type { Friend } from '../../data/contracts';

type Options = { load: () => Promise<Result<Friend[]>>; initial: Set<string> };
export async function pickFriendWatchers(_options: Options): Promise<Friend[] | null> {
  return null;
}
export function FriendPicker(
  _props: Options & { onDone: (picked: Friend[]) => void; onCancel: () => void; onInvite?: () => void },
) {
  return null;
}
export function friendsSummary(_usernames: string[]) {
  return 'None';
}
