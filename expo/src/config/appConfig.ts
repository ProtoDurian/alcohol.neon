import { DevOverrides } from './devOverrides';
import { landscapes } from './landscapes';
// fallow-ignore-next-line unused-type
export type Landscape = keyof typeof landscapes;
// fallow-ignore-next-line unused-type
export type FirebaseConfig = typeof landscapes.pichu.firebase;
const defines = {
  landscape: process.env.EXPO_PUBLIC_NEON_LANDSCAPE,
  logtoEndpoint: process.env.EXPO_PUBLIC_NEON_LOGTO_ENDPOINT,
  logtoAppId: process.env.EXPO_PUBLIC_NEON_LOGTO_APP_ID,
  zincBaseUrl: process.env.EXPO_PUBLIC_NEON_ZINC_URL,
  zincResource: process.env.EXPO_PUBLIC_NEON_ZINC_RESOURCE,
  airwallexEnv: process.env.EXPO_PUBLIC_NEON_AIRWALLEX_ENV,
  nfcTagBaseUrl: process.env.EXPO_PUBLIC_NEON_NFC_TAG_BASE_URL,
};
function valid(value?: string | null): value is Landscape {
  return !!value && Object.hasOwn(landscapes, value);
}
function resolveForPackage(packageName: string, overrides = new DevOverrides(), release = false) {
  const forced = defines.landscape || overrides.landscape;
  const segment = packageName.split('.')[2];
  const landscape: Landscape = valid(forced) ? forced : valid(segment) ? segment : release ? 'raichu' : 'pichu';
  const fields = {
    revenueCatAppleKey: '',
    revenueCatGoogleKey: '',
    ...landscapes.lapras,
    ...landscapes[landscape],
    ...overrides.fields,
  };
  const zincResource = defines.zincResource ?? fields.zincResource;
  const env = (defines.airwallexEnv || fields.airwallexEnv).trim().toLowerCase();
  const airwallexEnv =
    env === 'prod' || env === 'production' ? 'production' : env === 'staging' || env === 'preview' ? env : 'demo';
  const socialConnectorIds: Record<string, string> = landscape === 'pichu' ? landscapes.pichu.socialConnectorIds : {};
  return {
    ...fields,
    landscape,
    airwallexEnv,
    zincResource,
    logtoEndpoint: defines.logtoEndpoint || fields.logtoEndpoint,
    logtoAppId: defines.logtoAppId || fields.logtoAppId,
    zincBaseUrl: defines.zincBaseUrl || fields.zincBaseUrl,
    nfcTagBaseUrl: defines.nfcTagBaseUrl || fields.nfcTagBaseUrl,
    apiResources: zincResource ? [zincResource] : [],
    socialSignIn: landscape === 'pichu',
    socialConnectorIds,
    firebase:
      landscape === 'pichu'
        ? {
            ...landscapes.pichu.firebase,
            ios: { ...landscapes.pichu.firebase.ios, apiKey: process.env.EXPO_PUBLIC_NEON_FIREBASE_IOS_API_KEY ?? '' },
            android: {
              ...landscapes.pichu.firebase.android,
              apiKey: process.env.EXPO_PUBLIC_NEON_FIREBASE_ANDROID_API_KEY ?? '',
            },
          }
        : null,
    revenueCatAppleKey: fields.revenueCatAppleKey ?? '',
    revenueCatGoogleKey: fields.revenueCatGoogleKey ?? '',
  };
}
export const AppConfig = {
  current: resolveForPackage(''),
  resolveForPackage,
  initialize(packageName: string, raw: string | null, release: boolean) {
    this.current = resolveForPackage(packageName, DevOverrides.parse(raw), release);
  },
};
