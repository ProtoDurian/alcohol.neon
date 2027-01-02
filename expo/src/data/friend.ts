import { list, object, text } from '../api/decode';
import type { Problem } from '../core/problem';
// fallow-ignore-next-line unused-export
export const isRequestResolved = (p: Problem) => p.type.includes('friend_request_resolved');
// fallow-ignore-next-line unused-export
export const maxWatchers = 20;

export function optionalDate(raw: unknown) {
  if (typeof raw !== 'string') return null;
  const date = new Date(raw);
  return Number.isNaN(date.getTime()) ? null : date;
}
export function friend(value: unknown) {
  const data = object(value);
  return { userId: text(data.userId), username: text(data.username ?? '') };
}
export function candidate(value: unknown) {
  return { ...friend(value), relation: text(object(value).relation ?? 'none') };
}
function friendRequest(value: unknown) {
  const data = object(value);
  return { ...friend(value), requestId: text(data.requestId), createdAtUtc: optionalDate(data.createdAtUtc) };
}
export function requests(value: unknown) {
  const data = object(value);
  return { incoming: list(friendRequest)(data.incoming ?? []), outgoing: list(friendRequest)(data.outgoing ?? []) };
}
export function watchers(value: unknown) {
  const data = object(value);
  return { habitId: text(data.habitId ?? ''), friends: list(friend)(data.friends ?? []) };
}
