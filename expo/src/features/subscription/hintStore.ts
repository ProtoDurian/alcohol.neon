import { files, type Storage } from '../../config/storage';

type Hints = Record<string, { notNow: number; until: string }>;
export class HintStore {
  static readonly pause = 30 * 86400000;
  private hints?: Hints;
  private readonly storage: Storage;
  constructor(
    readonly userId: string | null,
    options: { storage?: Storage } = {},
  ) {
    this.storage = options.storage ?? files;
  }
  private async load() {
    if (this.hints) return this.hints;
    let hints: Hints = {};
    try {
      const raw = await this.storage.read('hints');
      if (raw) {
        const saved = JSON.parse(raw);
        if (saved.userId === this.userId) hints = saved.hints ?? {};
      }
    } catch {
      /* Start fresh. */
    }
    this.hints ??= hints;
    return this.hints;
  }
  async due(key: string, now: Date) {
    const hint = (await this.load())[key];
    if (!hint) return true;
    if (hint.notNow >= 2) return false;
    return !(now.getTime() < Date.parse(hint.until));
  }
  async notNow(key: string, now: Date) {
    const hints = await this.load();
    hints[key] = {
      notNow: (hints[key]?.notNow ?? 0) + 1,
      until: new Date(now.getTime() + HintStore.pause).toISOString(),
    };
    try {
      await this.storage.write('hints', JSON.stringify({ userId: this.userId, hints }));
    } catch {
      /* Keep the choice for this run. */
    }
  }
}
