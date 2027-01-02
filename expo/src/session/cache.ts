import {
  type ConfigurationPrincipalRes,
  decodeConfigurationPrincipalRes,
  decodeHabitOverviewResponse,
  type HabitOverviewResponse,
} from '../api/zinc';
import { files, type Storage } from '../config/storage';

const key = 'session_cache';
let queue = Promise.resolve();
let epoch = 0;
export class SessionCache {
  static readonly maxAge = 7 * 86400000;
  constructor(private storage: Storage = files) {}
  private async read() {
    try {
      const json = await this.storage.read(key);
      return json ? JSON.parse(json) : null;
    } catch {
      return null;
    }
  }
  async load(userId: string, now = new Date()) {
    await queue;
    const data = await this.read();
    if (!data || data.userId !== userId) return null;
    try {
      const savedAt = new Date(data.savedAt);
      if (!Number.isFinite(savedAt.getTime()) || now.getTime() - savedAt.getTime() > SessionCache.maxAge) return null;
      return {
        config: decodeConfigurationPrincipalRes(data.config),
        overview: decodeHabitOverviewResponse(data.overview),
        savedAt,
      };
    } catch {
      return null;
    }
  }
  private write(userId: string, fields: object) {
    const current = epoch;
    queue = queue
      .then(async () => {
        if (current !== epoch) return;
        const previous = await this.read();
        const saved = previous?.userId === userId ? previous : { userId };
        await this.storage.write(key, JSON.stringify({ ...saved, ...fields }));
      })
      .catch(() => {
        /* The next launch can fetch Today. */
      });
    return queue;
  }
  saveConfig(userId: string, config: ConfigurationPrincipalRes) {
    return this.write(userId, { config });
  }
  saveOverview(userId: string, overview: HabitOverviewResponse) {
    return this.write(userId, { overview, savedAt: new Date().toISOString() });
  }
  clear() {
    epoch++;
    queue = queue
      .then(() => this.storage.write(key, null))
      .catch(() => {
        /* The user id still guards reads. */
      });
    return queue;
  }
}
