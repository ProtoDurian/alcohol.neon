import type { InboxItem } from '../../data/contracts';

export type InboxKind =
  | { type: 'friendRequest'; requestId: string }
  | { type: 'friendAccepted'; friendUserId: string }
  | { type: 'friendMissed'; userId: string; habitId: string | null; localDate: string | null }
  | { type: 'freezePolicy' }
  | { type: 'stravaDone'; sportType: string | null }
  | { type: 'plain' };

const plain: InboxKind = { type: 'plain' };

export function inboxKindOf(n: InboxItem): InboxKind {
  let data: Record<string, unknown> = {};
  try {
    const decoded: unknown = n.data == null ? null : JSON.parse(n.data);
    if (decoded && typeof decoded === 'object' && !Array.isArray(decoded)) data = decoded as Record<string, unknown>;
  } catch {
    // Unreadable data reads as a plain notice.
  }
  const str = (key: string) => {
    const v = data[key];
    return typeof v === 'string' && v ? v : null;
  };
  switch (n.kind) {
    case 'friend_request': {
      const requestId = str('requestId');
      return requestId === null ? plain : { type: 'friendRequest', requestId };
    }
    case 'friend_accepted': {
      const friendUserId = str('friendUserId') ?? n.actorUserId;
      return friendUserId === null ? plain : { type: 'friendAccepted', friendUserId };
    }
    case 'friend_missed': {
      const userId = str('userId') ?? n.actorUserId;
      return userId === null
        ? plain
        : { type: 'friendMissed', userId, habitId: str('habitId'), localDate: str('localDate') };
    }
    case 'freeze_policy':
      return { type: 'freezePolicy' };
    case 'strava_done':
      return { type: 'stravaDone', sportType: str('sportType') };
    default:
      return plain;
  }
}
