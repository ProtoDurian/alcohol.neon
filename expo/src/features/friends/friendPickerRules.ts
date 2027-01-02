import type { Friend } from '../../data/contracts';
import { maxWatchers } from '../../data/friend';

export function friendsSummary(usernames: string[]) {
  const n = usernames.length;
  if (n === 0) return 'None';
  if (n === 1) return `Tell ${usernames[0]}`;
  return n <= 3 ? `Tell ${usernames[0]} and ${n - 1} more` : `Tell ${n} friends`;
}

/** A pick of someone who is no longer a friend can't be told. */
export function stillFriends(picked: string[], friends: Friend[]) {
  const ids = new Set(friends.map(f => f.userId));
  return picked.filter(id => ids.has(id));
}

export function togglePick(picked: string[], id: string) {
  if (picked.includes(id)) return picked.filter(p => p !== id);
  return picked.length < maxWatchers ? [...picked, id] : picked;
}

export function selectRows(picked: string[], rows: Friend[]) {
  return [...picked, ...rows.map(f => f.userId).filter(id => !picked.includes(id))];
}

export function pickedFriends(picked: string[], friends: Friend[]) {
  const byId = new Map(friends.map(f => [f.userId, f]));
  return picked.flatMap(id => byId.get(id) ?? []);
}

export function pickerView(friends: Friend[], picked: string[], query: string, onlyPicked: boolean) {
  const q = query.trim().toLowerCase();
  const rows = friends.filter(f => (!onlyPicked || picked.includes(f.userId)) && f.username.toLowerCase().includes(q));
  const count = picked.length;
  const full = count >= maxWatchers;
  const extra = rows.filter(f => !picked.includes(f.userId)).length;
  let note: string | null = null;
  if (full) note = `${maxWatchers} is the limit. Deselect someone to add another.`;
  else if (extra + count > maxWatchers) note = `Pick up to ${maxWatchers}. Search to select a smaller group.`;
  return {
    rows,
    full,
    count: `${count} of ${maxWatchers} selected`,
    selectAll: extra > 0 && extra + count <= maxWatchers ? (q ? 'Select results' : 'Select all') : null,
    clearAll: count > 0,
    note,
  };
}
