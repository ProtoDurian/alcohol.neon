export type Appearance = 'system' | 'light' | 'dark';
type Storage = { read(): Promise<string | null>; save(json: string): Promise<void> };
export function isDark(mode: Appearance, phone: string | null | undefined) {
  return mode === 'system' ? phone === 'dark' : mode === 'dark';
}
export class AppearanceSetting {
  private mode: Appearance = 'system';
  private listeners = new Set<() => void>();
  private write = Promise.resolve();
  constructor(private storage: Storage) {}
  get = () => this.mode;
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  private change(mode: Appearance) {
    this.mode = mode;
    for (const listener of this.listeners) listener();
  }
  async load() {
    const pending = this.write;
    try {
      const raw = await this.storage.read();
      const value = raw ? JSON.parse(raw)?.themeMode : undefined;
      if (this.write === pending) this.change(value === 'light' || value === 'dark' ? value : 'system');
    } catch {
      // An unavailable preference leaves the current choice in place.
    }
  }
  set = (mode: Appearance) => {
    this.change(mode);
    this.write = this.write.then(() => this.storage.save(JSON.stringify({ themeMode: mode }))).catch(() => {});
    return this.write;
  };
}
