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
  parse,
  Rejected,
  redirect,
  resource,
  zinc,
} from './logto';

type Session = { idToken: string; refresh: string; access: string; expires: number; web: boolean; name?: string };
type Store = { read(): Promise<string | null>; save(session: string): Promise<void>; clear(): Promise<void> };
type Status = 'loading' | 'signedOut' | 'busy' | 'retry' | 'failed';
export type State = { status: Status } | { status: 'signedIn'; name: string };
type Timing = { method: 'apple' | 'google'; ms: number };

export class Auth {
  private session?: Session;
  private work?: Promise<void>;
  private cleanup?: Promise<void>;
  private writing?: Promise<void>;
  private generation = 0;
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
  }
  private async grant(api: Logto, previous: Session) {
    const config = await api.discovery();
    const form = new URLSearchParams({
      client_id: client,
      grant_type: 'refresh_token',
      refresh_token: previous.refresh,
      resource,
    });
    const result = await api.api(config.token_endpoint, 'POST', form);
    const idToken = result.id_token ?? previous.idToken;
    if (result.id_token) {
      const id = await api.identity(idToken, config);
      if (id.sub !== claims(previous.idToken.split('.')[1]).sub) throw new Rejected();
    }
    if (!result.access_token || !(result.expires_in > 0)) throw new Rejected();
    return {
      ...previous,
      idToken,
      refresh: result.refresh_token ?? previous.refresh,
      access: result.access_token,
      expires: Date.now() + result.expires_in * 1000,
    };
  }
  private async profile(session: Session, appleCode?: string) {
    const headers = { Authorization: `Bearer ${session.access}`, 'Content-Type': 'application/json' };
    const request = async (path: string, method: string, data?: object) => {
      const result = await this.device.request(zinc + path, method, headers, data ? JSON.stringify(data) : null);
      if (result.status >= 300) throw new ApiError(result.status, 'profile');
      return parse(result.body);
    };
    let profile: { principal?: { username?: string } };
    try {
      profile = await request('/Me/All', 'GET');
    } catch (error) {
      if (!(error instanceof ApiError) || error.status !== 404) throw error;
      const { access, idToken } = session;
      profile = { principal: await request('', 'POST', { idToken, accessToken: access }) };
    }
    if (appleCode) void request('/Me/Apple', 'PUT', { authorizationCode: appleCode }).catch(() => {});
    const id = claims(session.idToken.split('.')[1]);
    return id.name || profile.principal?.username || id.username || '';
  }
  private save(session: Session) {
    this.writing = this.store.save(JSON.stringify(session));
    return this.writing;
  }
  private async finish(session: Session, version: number, appleCode?: string) {
    if (version !== this.generation) return;
    this.session = session;
    await this.save(session);
    if (version !== this.generation) return;
    if (!session.name || appleCode) {
      try {
        session.name = await this.profile(session, appleCode);
      } catch {
        const id = claims(session.idToken.split('.')[1]);
        session.name = id.name || id.username;
      }
      if (version !== this.generation) return;
      await this.save(session);
    }
    if (version === this.generation) this.publish({ status: 'signedIn', name: session.name ?? '' });
  }
  private run(action: (version: number) => Promise<void>, restore: boolean) {
    if (this.work) return this.work;
    const version = this.generation;
    this.work = action(version)
      .catch(async error => {
        if (version !== this.generation) return;
        if (error instanceof Cancelled) this.publish({ status: 'signedOut' });
        else if (
          (restore || this.session) &&
          (error instanceof Rejected || (error instanceof ApiError && [400, 401].includes(error.status)))
        ) {
          this.session = undefined;
          this.publish({ status: 'signedOut' });
          await this.store.clear();
        } else this.publish({ status: restore || this.session ? 'retry' : 'failed' });
      })
      .finally(() => {
        this.work = undefined;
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
      const session: Session = parse(raw);
      if (!session.refresh || !session.idToken) throw new Rejected();
      this.session = session;
      const api = new Logto(this.device);
      const fresh = session.expires > Date.now() && session.access ? session : await this.grant(api, session);
      await this.finish(fresh, version);
    }, true);
  }
  signIn(method: Method, ask: Ask) {
    if (this.state.status !== 'signedOut' && this.state.status !== 'failed') return;
    const start = performance.now();
    if (this.work) return this.work;
    this.publish({ status: 'busy' });
    return this.run(async version => {
      await this.cleanup;
      if (version !== this.generation) return;
      const api = new Logto(this.device);
      const web = method !== 'email' && !this.device[method];
      const { url, state, verifier, nonce, config } = await api.authorize(method, web);
      const result = web
        ? { callback: await this.device.browser(url), appleCode: undefined }
        : await new Experience(api, ask).run(method, url);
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
      this.session = initial;
      await this.save(initial);
      const session = await this.grant(api, initial);
      await this.finish(session, version, result.appleCode);
      if (method !== 'email' && version === this.generation)
        this.timing({ method, ms: Math.round(performance.now() - start) });
    }, false);
  }
  signOut() {
    const old = this.session;
    this.generation++;
    this.session = undefined;
    this.publish({ status: 'signedOut' });
    const pending = this.writing;
    this.cleanup = (async () => {
      await pending?.catch(() => {});
      await this.store.clear();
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
    })().catch(() => {});

    return this.cleanup;
  }
}
