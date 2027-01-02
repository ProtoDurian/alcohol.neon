// A store that never answers, as in Flutter's test: each app then waits its own 2 seconds.
export const initConnection = () => new Promise<boolean>(() => {});
export const getStorefront = () => Promise.resolve('');
export const endConnection = () => Promise.resolve();
