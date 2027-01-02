import { AppConfig } from '../config/appConfig';
import { type Ask, Experience } from './experience';
import {
  ApiError,
  Cancelled,
  callbackCode,
  claims,
  client,
  type Device,
  Logto,
  type Method,
  Offline,
  parse,
  Rejected,
  redirect,
  resource,
  zinc,
} from './logto';
import { NativeSignInStore } from './nativeStore';

type Session = {
  idToken: string;
  refresh: string;
  access: string;
  expires: number;
  web: boolean;
  name?: string;
  provisioned?: boolean;
};
type Store = { read(): Promise<string | null>; save(session: string): Promise<void>; clear(): Promise<void> };
type Status = 'loading' | 'signedOut' | 'busy' | 'retry' | 'failed';
export type State = { status: Status; offline?: boolean } | { status: 'signedIn'; name: string };
type Timing = { method: 'apple' | 'google'; ms: number };

class DeadGrant extends Error {}

export class Auth {
  private session?: Session;
  readonly nativeStore = new NativeSignInStore();
  private renewedAt = 0;
  signedOutNotice: string | null = null;
  private linkNotice: string | null = null;
  // fallow-ignore-next-line unused-class-member
  takeLinkNotice() {
    const notice = this.linkNotice;
    this.linkNotice = null;
    return notice;
  }
  // fallow-ignore-next-line unused-class-member
  takeSignedOutNotice() {
    const notice = this.signedOutNotice;
    this.signedOutNotice = null;
    return notice;
  }
  private listeners = new Set<(state: State) => void>();
  subscribe(listener: (state: State) => void) {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }
  get status() {
    return this.state.status;
  }
  claims(): { sub: string; name?: string; email?: string } | null {
    return this.session && this.status === 'signedIn' ? claims(this.session.idToken.split('.')[1]) : null;
  }
  idToken() {
    return this.status === 'signedIn' ? (this.session?.idToken ?? null) : null;
  }
  // fallow-ignore-next-line unused-class-member
  async confirmApple() {
    try {
      return (await this.device.apple?.(await this.device.random(), await this.device.random(), false))?.code ?? null;
    } catch {
      return null;
    }
  }
  async zincAccessToken(refused?: string): Promise<string | null> {
    let timeout: ReturnType<typeof setTimeout> | undefined;
    const deadline = new Promise<never>((_, reject) => {
      timeout = setTimeout(() => reject(new DOMException('Token request timed out', 'TimeoutError')), 20000);
    });
    // The grant stays in flight after the caller times out. Never spend it twice.
    try {
      return await Promise.race([this.accessToken(refused), deadline]);
    } finally {
      clearTimeout(timeout);
    }
  }
  private async accessToken(refused?: string): Promise<string | null> {
    const version = this.generation;
    if (this.status !== 'signedIn' || !resource) return null;
    if (this.work) {
      await this.work;
      if (version !== this.generation || !this.session) return null;
      if (this.session.expires <= Date.now()) throw new Offline();
    }
    const session = this.session;
    if (!session || version !== this.generation) return null;
    if (session.expires > Date.now() && (!refused || refused !== session.access || Date.now() - this.renewedAt < 60000))
      return session.access;
    if (refused) this.renewedAt = Date.now();
    let failure: unknown;
    const work = this.run(async () => {
      try {
        const fresh = await this.grant(new Logto(this.device), session, version);
        if (version !== this.generation) return;
        this.session = fresh;
        await this.save(fresh);
      } catch (error) {
        failure = error;
        throw error;
      }
    }, true);
    await work;
    if (version !== this.generation || !this.session) return null;
    if (failure) throw failure;
    return this.session.access;
  }

  private work?: Promise<void>;
  private cleanup?: Promise<void>;
  private writing?: Promise<void>;
  private generation = 0;
  private apple?: { code: string; expires: number; timer: ReturnType<typeof setTimeout> };
  private state: State = { status: 'loading' };
  constructor(
    private device: Device,
    private store: Store,
    private change: (state: State) => void,
    private timing: (entry: Timing) => void,
  ) {}
  private publish(state: State) {
    this.state = state;
    this.change(state);
    for (const listener of this.listeners) listener(state);
  }
  private dropApple() {
    if (this.apple) clearTimeout(this.apple.timer);
    this.apple = undefined;
  }
  private async grant(api: Logto, previous: Session, version: number) {
    const config = await api.discovery();
    const form = new URLSearchParams({
      client_id: client,
      grant_type: 'refresh_token',
      refresh_token: previous.refresh,
      ...(resource ? { resource } : {}),
    });
    const result = await api.api(config.token_endpoint, 'POST', form).catch(error => {
      if (error instanceof ApiError && [400, 401].includes(error.status)) throw new DeadGrant();
      throw error;
    });
    // The old grant has been spent. Persist the replacement before any key
    // lookup, keeping the previous verified identity until validation succeeds.
    if (result.refresh_token) {
      previous.refresh = result.refresh_token;
      previous.expires = 0;
      if (version === this.generation) await this.save(previous);
    }
    if (version !== this.generation) return previous;
    const idToken = result.id_token ?? previous.idToken;
    if (result.id_token) {
      const id = await api.identity(idToken, config);
      if (id.sub !== claims(previous.idToken.split('.')[1]).sub) throw new DeadGrant();
    }
    if (!result.access_token || !(result.expires_in > 0)) throw new Error('Missing access token');
    return {
      ...previous,
      idToken,
      access: result.access_token,
      expires: Date.now() + result.expires_in * 1000,
    };
  }
  private async profile(session: Session) {
    const headers = { Authorization: `Bearer ${session.access}`, 'Content-Type': 'application/json' };
    const request = async (path: string, method: string, data?: object) => {
      const result = await this.device
        .request(zinc + path, method, headers, data ? JSON.stringify(data) : null)
        .catch(() => {
          throw new Offline();
        });
      if (result.status >= 300) throw new ApiError(result.status, 'profile');
      return parse(result.body);
    };
    let profile: { principal?: { username?: string } };
    try {
      profile = await request('/Me/All', 'GET');
    } catch (error) {
      if (!(error instanceof ApiError) || error.status !== 404) throw error;
      const { access, idToken } = session;
      try {
        profile = { principal: await request('', 'POST', { idToken, accessToken: access }) };
      } catch (creation) {
        // A concurrent request already created this user.
        if (!(creation instanceof ApiError) || creation.status !== 409) throw creation;
        profile = {};
      }
    }
    const apple = this.apple;
    if (apple && apple.expires > Date.now()) {
      // Consume the one-use code once. The upload must not delay Today or its timing.
      this.dropApple();
      void this.nativeStore.markSignedInWithApple(claims(session.idToken.split('.')[1]).sub);
      void request('/Me/Apple', 'PUT', { authorizationCode: apple.code }).catch(() => {});
    }
    const id = claims(session.idToken.split('.')[1]);
    return id.name || profile.principal?.username || id.username || '';
  }
  private save(session: Session) {
    this.writing = this.store.save(JSON.stringify(session));
    return this.writing;
  }
  private async finish(session: Session, version: number) {
    if (version !== this.generation) return;
    this.session = session;
    await this.save(session);
    if (version !== this.generation) return;
    if (!session.provisioned || this.apple) {
      try {
        session.name = await this.profile(session);
      } catch (error) {
        if (!(error instanceof ApiError) || error.status !== 401 || version !== this.generation) throw error;
        session = await this.grant(new Logto(this.device), session, version);
        if (version !== this.generation) return;
        this.session = session;
        await this.save(session);
        if (version !== this.generation) return;
        session.name = await this.profile(session);
      }
      if (version !== this.generation) return;
      session.provisioned = true;
      await this.save(session);
    }
    if (version === this.generation) void this.nativeStore.saveSignedInInApp(!session.web);
    if (version === this.generation) this.publish({ status: 'signedIn', name: session.name ?? '' });
  }
  private run(action: (version: number) => Promise<void>, restore: boolean) {
    if (this.work) return this.work;
    const version = this.generation;
    this.work = action(version)
      .catch(async error => {
        if (version !== this.generation) return;
        if (error instanceof Cancelled) this.publish({ status: 'signedOut' });
        else if (error instanceof DeadGrant) {
          this.session = undefined;
          this.renewedAt = 0;
          void this.nativeStore.saveSignedInInApp(false);
          this.dropApple();
          await this.store.clear().catch(() => {});
          if (version === this.generation) this.publish({ status: restore ? 'signedOut' : 'failed' });
        } else {
          if (this.state.status === 'signedIn') return;
          const status = restore || this.session ? 'retry' : 'failed';
          this.publish(error instanceof Offline ? { status, offline: true } : { status });
        }
      })
      .finally(() => {
        if (version === this.generation) this.work = undefined;
      });
    return this.work;
  }
  restore() {
    if (this.state.status === 'busy' || this.state.status === 'signedOut' || this.state.status === 'failed') return;
    return this.run(async version => {
      const raw = await this.store.read();
      if (version !== this.generation) return;
      if (!raw) {
        this.publish({ status: 'signedOut' });
        return;
      }
      let session: Session;
      try {
        session = parse(raw);
        if (!session?.refresh || !session.idToken || !claims(session.idToken.split('.')[1]).sub) throw new DeadGrant();
      } catch {
        throw new DeadGrant();
      }
      this.session = session;
      const api = new Logto(this.device);
      const fresh = session.expires > Date.now() && session.access ? session : await this.grant(api, session, version);
      await this.finish(fresh, version);
    }, true);
  }
  signIn(method: Method, ask: Ask) {
    if (this.state.status !== 'signedOut' && this.state.status !== 'failed') return;
    const start = performance.now();
    if (this.work) return this.work;
    this.linkNotice = null;
    this.publish({ status: 'busy' });
    return this.run(async version => {
      await this.cleanup;
      if (version !== this.generation) return;
      const api = new Logto(this.device);
      const web = !AppConfig.current.socialSignIn || (method !== 'email' && !this.device[method]);
      const { url, state, verifier, nonce, config } = await api.authorize(method, web);
      const result = web
        ? { callback: await this.device.browser(url), appleCode: undefined }
        : await new Experience(api, ask, this.nativeStore).run(method, url);
      if (!result.callback) throw new Cancelled();
      const code = callbackCode(result.callback, state);
      const form = new URLSearchParams({
        client_id: client,
        grant_type: 'authorization_code',
        redirect_uri: redirect,
        code,
        code_verifier: verifier,
      });
      const resultTokens = await api.api(config.token_endpoint, 'POST', form);
      const idToken = resultTokens.id_token;
      await api.identity(idToken, config, nonce);
      const refresh = resultTokens.refresh_token;
      if (!refresh) throw new Rejected();
      const initial = { refresh, idToken, web, access: '', expires: 0 };
      // A temporary outage during the resource grant must leave a retryable session.
      if (version !== this.generation) return;
      this.session = initial;
      await this.save(initial);
      if (version !== this.generation) return;
      if ('linkNotice' in result) this.linkNotice = result.linkNotice;
      if (result.appleCode && result.appleCode.expires > Date.now()) {
        this.apple = {
          ...result.appleCode,
          timer: setTimeout(() => this.dropApple(), result.appleCode.expires - Date.now()),
        };
      }
      const session = await this.grant(api, initial, version);
      await this.finish(session, version);
      if (method !== 'email' && version === this.generation)
        this.timing({ method, ms: Math.round(performance.now() - start) });
    }, false);
  }
  signOut() {
    const old = this.session;
    const pending = this.work;
    const writing = this.writing;
    this.work = undefined;
    this.dropApple();
    this.generation++;
    this.renewedAt = 0;
    this.linkNotice = null;
    void this.nativeStore.saveSignedInInApp(false);
    this.session = undefined;
    this.publish({ status: 'signedOut' });
    this.cleanup = (async () => {
      await writing?.catch(() => {});
      const cleared = await this.store.clear().then(
        () => true,
        () => false,
      );
      await pending?.catch(() => {});
      try {
        if (!old) return;
        const api = new Logto(this.device);
        const config = await api.discovery();
        await api
          .api(config.revocation_endpoint, 'POST', new URLSearchParams({ client_id: client, token: old.refresh }))
          .catch(() => {});
        if (old.web) {
          const url = new URL(config.end_session_endpoint);
          if (url.origin !== new URL(config.issuer).origin) return;
          url.search = new URLSearchParams({ client_id: client, post_logout_redirect_uri: redirect }).toString();
          await this.device.browser(url.href);
        }
      } finally {
        if (!cleared) await this.store.clear();
      }
    })().catch(() => {});

    return this.cleanup;
  }
}
