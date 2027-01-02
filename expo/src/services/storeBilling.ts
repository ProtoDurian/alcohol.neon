import type { CustomerInfo, PurchasesStoreProduct, StoreProductChangeInfo } from 'react-native-purchases';
import { AppConfig } from '../config/appConfig';

export type StoreOutcome = 'purchased' | 'cancelled' | 'pending' | 'failed' | 'unsure' | 'otherAccount' | 'unavailable';
export type StorePrice = { productId: string; text: string; amount: number; currency: string };
export type StoreProduct = { productId: string; basePlanId?: string | null };
type PurchaseOptions = {
  basePlanId?: string | null;
  replacing?: string | null;
  deferred?: boolean;
  current?: () => boolean;
};
export class StoreResult {
  constructor(
    readonly outcome: StoreOutcome,
    readonly entitlements: ReadonlySet<string> = new Set(),
  ) {}
}
export interface StoreBilling {
  readonly company: string;
  readonly lastError: string | null;
  signIn(userId: string, current?: () => boolean): Promise<boolean>;
  prices(products: StoreProduct[]): Promise<Map<string, StorePrice>>;
  sync(): Promise<StoreResult>;
  buy(productId: string, options?: PurchaseOptions): Promise<StoreResult>;
  restore(): Promise<StoreResult>;
  manageUrl(): Promise<string>;
}
export function describeStoreError(error: unknown) {
  if (error && typeof error === 'object' && 'code' in error)
    return [error.code, 'message' in error ? error.message : null].join(' ').trim();
  return String(error);
}
function match(found: PurchasesStoreProduct[], id: string, basePlan?: string | null) {
  const exact = basePlan == null ? undefined : found.find(p => p.identifier === `${id}:${basePlan}`);
  return exact ?? found.find(p => p.identifier === id) ?? found.find(p => p.identifier.startsWith(`${id}:`));
}
function active(info: CustomerInfo) {
  return new StoreResult('purchased', new Set(Object.keys(info.entitlements.active)));
}
export class RevenueCatBilling implements StoreBilling {
  private userId: string | null = null;
  private static signingIn = Promise.resolve();
  private static configured = false;
  private ios = false;
  lastError: string | null = null;
  constructor(
    private readonly options: {
      config?: typeof AppConfig.current;
      native?: () => Promise<{
        applicationId: string | null;
        ios: boolean;
        sdk: Pick<typeof import('react-native-purchases').default, 'isConfigured' | 'configure' | 'getAppUserID'> & {
          logIn(userId: string): Promise<unknown>;
        };
      }>;
    } = {},
  ) {}
  get company() {
    return this.ios ? 'Apple' : 'Google Play';
  }
  async signIn(userId: string, current = () => true) {
    const attempt = RevenueCatBilling.signingIn.then(() => this.configure(userId, current));
    RevenueCatBilling.signingIn = attempt.then(() => undefined);
    return attempt;
  }
  static signOut(userId: string) {
    // Serialize with configuration so a late login cannot put the old account back.
    const logout = RevenueCatBilling.signingIn.then(async () => {
      if (!RevenueCatBilling.configured) return;
      const { default: Purchases } = await import('react-native-purchases');
      if ((await Purchases.getAppUserID()) === userId) await Purchases.logOut();
    });
    RevenueCatBilling.signingIn = logout.catch(() => {
      // The next operation checks native identity again before it can proceed.
    });
    return RevenueCatBilling.signingIn;
  }
  forget() {
    this.userId = null;
    this.lastError = null;
  }
  private async configure(userId: string, current: () => boolean) {
    if (!current()) return false;
    this.forget();
    try {
      const native = await this.options.native?.();
      this.ios = native?.ios ?? (await import('react-native')).Platform.OS === 'ios';
      const config = this.options.config ?? AppConfig.current;
      const apiKey = this.ios ? config.revenueCatAppleKey : config.revenueCatGoogleKey;
      if (!apiKey) {
        this.lastError = 'This build has no RevenueCat key.';
        return false;
      }
      const applicationId = native ? native.applicationId : (await import('expo-application')).applicationId;
      if (
        applicationId !== 'cloud.durian.pichu.alcohol.neon.app' ||
        config.landscape !== 'pichu' ||
        !apiKey.startsWith('test_')
      ) {
        this.lastError = 'This build requires the RevenueCat Test Store.';
        return false;
      }
      const Purchases = native?.sdk ?? (await import('react-native-purchases')).default;
      const configured = await Purchases.isConfigured();
      if (!current()) return false;
      if (!configured) {
        Purchases.configure({
          apiKey,
          appUserID: userId,
          dangerousSettings: { forceAllowTestStoreInReleaseBuilds: true },
        });
      } else if ((await Purchases.getAppUserID()) !== userId) {
        if (!current()) return false;
        await Purchases.logIn(userId);
      }
      if (!native) RevenueCatBilling.configured = true;
      if (!current()) return false;
      this.userId = userId;
      this.lastError = null;
      return true;
    } catch (error) {
      if (!current()) return false;
      this.lastError = `RevenueCat sign-in: ${describeStoreError(error)}`;
      return false;
    }
  }
  async prices(products: StoreProduct[]) {
    const { default: Purchases } = await import('react-native-purchases');
    const found = await Purchases.getProducts(products.map(p => p.productId));
    const prices = new Map<string, StorePrice>();
    for (const { productId, basePlanId } of products) {
      const product = match(found, productId, basePlanId);
      if (product)
        prices.set(productId, {
          productId: product.identifier,
          text: product.priceString,
          amount: product.price,
          currency: product.currencyCode,
        });
    }
    return prices;
  }
  async sync() {
    return this.guard(async () => {
      const { default: Purchases } = await import('react-native-purchases');
      if (!this.userId || (await Purchases.getAppUserID()) !== this.userId) return new StoreResult('otherAccount');
      return active((await Purchases.syncPurchasesForResult()).customerInfo);
    });
  }
  async buy(productId: string, options: PurchaseOptions = {}) {
    return this.guard(async () => {
      const { default: Purchases } = await import('react-native-purchases');
      const product = match(await Purchases.getProducts([productId]), productId, options.basePlanId);
      if (!product) return new StoreResult('failed');
      const mode = Purchases.STORE_REPLACEMENT_MODE;
      const change: StoreProductChangeInfo | null =
        options.replacing == null || this.ios
          ? null
          : {
              oldProductIdentifier: options.replacing,
              replacementMode: options.deferred ? mode.DEFERRED : mode.CHARGE_PRORATED_PRICE,
            };
      if (!this.userId || (await Purchases.getAppUserID()) !== this.userId) return new StoreResult('otherAccount');
      if (options.current && !options.current()) return new StoreResult('unavailable');
      return active((await Purchases.purchaseStoreProduct(product, change)).customerInfo);
    });
  }
  async restore() {
    return this.guard(async () => {
      const { default: Purchases } = await import('react-native-purchases');
      if (!this.userId || (await Purchases.getAppUserID()) !== this.userId) return new StoreResult('otherAccount');
      return active(await Purchases.restorePurchases());
    });
  }
  async manageUrl() {
    try {
      const { default: Purchases } = await import('react-native-purchases');
      const url = (await Purchases.getCustomerInfo()).managementURL;
      if (url?.startsWith('https://')) return url;
    } catch {
      /* Use the store's own page when RevenueCat is unavailable. */
    }
    return this.ios
      ? 'https://apps.apple.com/account/subscriptions'
      : 'https://play.google.com/store/account/subscriptions';
  }
  private async guard(call: () => Promise<StoreResult>) {
    try {
      return await call();
    } catch (error) {
      const code = error && typeof error === 'object' && 'code' in error ? String(error.code) : '0';
      return new StoreResult(RevenueCatBilling.outcomeOf(code));
    }
  }
  // RevenueCat's native bridge sends the SDK error codes as decimal strings.
  static outcomeOf(code: string): StoreOutcome {
    switch (code) {
      case '1':
        return 'cancelled';
      case '20':
        return 'pending';
      case '6':
        return 'purchased';
      case '7':
      case '13':
      case '40':
        return 'otherAccount';
      case '2':
      case '10':
      case '35':
      case '0':
      case '16':
      case '12':
      case '32':
      case '15':
        return 'unsure';
      case '23':
      case '11':
      case '17':
      case '33':
        return 'unavailable';
      default:
        return 'failed';
    }
  }
}
