import { files, type Storage } from '../config/storage';

export class NativeSignInStore {
  private queue = Promise.resolve();
  constructor(private storage: Storage = files) {}
  private async read(): Promise<Record<string, unknown>> {
    try {
      return JSON.parse((await this.storage.read('native_sign_in')) ?? '{}') ?? {};
    } catch {
      return {};
    }
  }
  private write(key: string, value: unknown) {
    this.queue = this.queue
      .then(async () => {
        const saved = await this.read();
        if (value == null) delete saved[key];
        else saved[key] = value;
        await this.storage.write('native_sign_in', JSON.stringify(saved));
      })
      .catch(() => {
        /* The person can re-enter the draft. */
      });
    return this.queue;
  }
  private async get(key: string) {
    await this.queue;
    return (await this.read())[key];
  }
  async draft(account: string) {
    const value = await this.get(`draft:${account}`);
    return typeof value === 'string' ? value : '';
  }
  saveDraft(account: string, value: string) {
    return this.write(`draft:${account}`, value || null);
  }
  async emailDraft(now = new Date()) {
    const saved = await this.get('email');
    if (
      !saved ||
      typeof saved !== 'object' ||
      !('email' in saved) ||
      !('at' in saved) ||
      typeof saved.email !== 'string' ||
      typeof saved.at !== 'string'
    )
      return null;
    const age = now.getTime() - Date.parse(saved.at);
    return age >= 0 && age < 3600000 ? saved.email : null;
  }
  saveEmailDraft(email: string | null, at = new Date()) {
    return this.write('email', email === null ? null : { email, at });
  }
  // fallow-ignore-next-line unused-class-member
  async signedInWithApple(uid: string) {
    return (await this.get(`apple:${uid}`)) === true;
  }
  markSignedInWithApple(uid: string) {
    return this.write(`apple:${uid}`, true);
  }
  // fallow-ignore-next-line unused-class-member
  async signedInInApp() {
    return (await this.get('inApp')) === true;
  }
  saveSignedInInApp(value: boolean) {
    return this.write('inApp', value || null);
  }
}
