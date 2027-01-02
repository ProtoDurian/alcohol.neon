export interface Storage {
  read(key: string): Promise<string | null>;
  write(key: string, value: string | null): Promise<void>;
}
let storage: Storage;
export function setStorage(value: Storage) {
  storage = value;
}
export const files: Storage = {
  read: key => storage.read(key),
  write: (key, value) => storage.write(key, value),
};
