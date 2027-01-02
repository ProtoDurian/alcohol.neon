// The browser session receives the callback directly. Never put its code in route history.
export function redirectSystemPath({ path }: { path: string }) {
  return path.startsWith('cloud.durian.pichu.alcohol.neon.app://callback') ||
    path.startsWith('com.googleusercontent.apps.')
    ? '/'
    : path;
}
