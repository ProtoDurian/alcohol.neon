import { files } from './storage';

const key = 'dev_overrides';
export class DevOverrides {
  constructor(
    readonly landscape: string | null = null,
    readonly fields: Record<string, string> = {},
  ) {}
  // fallow-ignore-next-line unused-class-member
  get isEmpty() {
    return this.landscape === null && !Object.keys(this.fields).length;
  }
  static parse(raw: string | null) {
    try {
      const data = JSON.parse(raw ?? '{}');
      if (data.landscape != null && typeof data.landscape !== 'string') return new DevOverrides();
      return new DevOverrides(
        data.landscape,
        Object.fromEntries(Object.entries(data.fields ?? {}).map(([k, v]) => [k, String(v)])),
      );
    } catch {
      return new DevOverrides();
    }
  }
  static async load() {
    try {
      return DevOverrides.parse(await files.read(key));
    } catch {
      return new DevOverrides();
    }
  }
  save() {
    return files.write(key, JSON.stringify(this));
  }
  static clear() {
    return files.write(key, null);
  }
}
