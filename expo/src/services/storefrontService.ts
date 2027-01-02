import { iso3166Alpha3ToAlpha2 } from '../core/iso3166';
export type StorefrontInfo = { platform: string; countryCode?: string | null };
export interface StorefrontService {
  resolve(): Promise<StorefrontInfo>;
}
async function country() {
  const store = await import('expo-iap');
  if (!(await store.initConnection())) throw new Error('Store connection failed');
  try {
    return await store.getStorefront();
  } finally {
    await store.endConnection();
  }
}
export class StoreStorefrontService implements StorefrontService {
  private static session: Promise<string | null> | null = null;
  constructor(
    private readonly read = country as () => Promise<string | null>,
    private readonly platform?: string,
    private readonly timeout = 2000,
  ) {}
  async resolve(): Promise<StorefrontInfo> {
    const platform = this.platform ?? ((await import('react-native')).Platform.OS === 'ios' ? 'ios' : 'android');
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      // A timeout only ends this caller's wait. A later answer stays available.
      StoreStorefrontService.session ??= this.read().catch(error => {
        StoreStorefrontService.session = null;
        throw error;
      });
      const raw = await Promise.race([
        StoreStorefrontService.session,
        new Promise<null>(resolve => {
          timer = setTimeout(() => resolve(null), this.timeout);
        }),
      ]);
      const code = raw?.length === 3 ? iso3166Alpha3ToAlpha2[raw.toUpperCase()] : raw;
      return { platform, countryCode: code?.length === 2 ? code.toUpperCase() : null };
    } catch {
      return { platform, countryCode: null };
    } finally {
      clearTimeout(timer);
    }
  }
}
