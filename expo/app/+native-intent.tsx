import { handleIntent } from '../src/features/nfc/intents';
export function redirectSystemPath({ path, initial }: { path: string; initial: boolean }) {
  // The browser session receives the callback directly. Never put its code in route history.
  if (
    path.startsWith('cloud.durian.pichu.alcohol.neon.app://callback') ||
    path.startsWith('com.googleusercontent.apps.')
  )
    return '/';
  return handleIntent(path, initial);
}
