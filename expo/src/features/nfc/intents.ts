import { parseLink } from './ndefUri';

const pending: string[] = [];
let listener: ((url: string) => void) | undefined;
export function subscribeIntents(receive: (url: string) => void) {
  listener = receive;
  for (const url of pending.splice(0)) receive(url);
  return () => {
    listener = undefined;
  };
}

export function handleIntent(path: string, initial: boolean) {
  const link = parseLink(path);
  if (!link) return path;
  const web = link.scheme === 'http:' || link.scheme === 'https:';
  const handled = web ? ['t', 'f', 'c'].includes(link.path[0]) : ['scan', 'quest', 'strava'].includes(link.host);
  if (!handled) return path;
  if (listener) listener(path);
  else pending.push(path);
  // The listener opens the destination after authentication. A warm callback
  // must leave the current screen on the stack, especially during Strava OAuth.
  return initial ? '/' : null;
}
