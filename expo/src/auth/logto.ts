import { p384 } from '@noble/curves/nist.js';
import { toByteArray } from 'base64-js';

export const redirect = 'cloud.durian.pichu.alcohol.neon.app://callback';
export const logto = 'https://api.lithium.alcohol.pichu.cluster.atomi.cloud';
export const zinc = 'https://api.zinc.alcohol.pichu.cluster.atomi.cloud/api/v1.0/User';
export const resource = 'https://api.zinc.alcohol.pichu';
export const client = 'k19tbzmnsndxnt1v6rfkm';
export const googleClient = '288030998390-ti43jsc1agj9126k6r1si2t5l9av7m4h.apps.googleusercontent.com';

export type Method = 'apple' | 'google' | 'email';
export type Response = { status: number; body: string; location: string; cookies: string[] };
export type Device = {
  request(url: string, method: string, headers: Record<string, string>, body: string | null): Promise<Response>;
  random(): Promise<string>;
  challenge(verifier: string): Promise<string>;
  browser(url: string): Promise<string | null>;
  google?: () => Promise<string | null>;
  apple?: (
    nonce: string,
    state: string,
  ) => Promise<{ token: string; code: string; state: string | null; firstName?: string; lastName?: string } | null>;
};
export class Cancelled extends Error {}
export class Rejected extends Error {}
export class Offline extends Error {}
export const offlineText = 'You’re offline. Check your connection and try again.';
export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    readonly data?: { relatedUser?: unknown; missingProfile?: string[] },
  ) {
    super('Request rejected');
  }
}
export function parse(body: string) {
  return body ? JSON.parse(body) : {};
}
function decode(encoded: string) {
  const value = encoded.replaceAll('-', '+').replaceAll('_', '/');
  return toByteArray(value.padEnd(Math.ceil(value.length / 4) * 4, '='));
}
export function claims(encoded: string) {
  return parse(new TextDecoder().decode(decode(encoded)));
}

export function callbackCode(callback: string, state: string) {
  const [base, query, extra] = callback.split('?');
  const params = new URLSearchParams(query);
  if (
    base !== redirect ||
    extra !== undefined ||
    callback.includes('#') ||
    params.getAll('state').length !== 1 ||
    params.get('state') !== state
  )
    throw new Rejected();
  if (params.get('error') === 'access_denied') throw new Cancelled();
  const code = params.get('code');
  if (!code || params.has('error') || params.getAll('code').length !== 1) throw new Rejected();
  return code;
}

// Discovery and redirect hops are confined to Pichu. Each attempt has its own cookies.
export class Logto {
  private cookies = new Map<string, string>();
  constructor(readonly device: Device) {}
  cookie(name: string, value: string) {
    this.cookies.set(name, value);
  }
  async send(path: string, method = 'GET', body?: object | URLSearchParams) {
    const url = new URL(path, logto);
    if (url.origin !== logto || url.username || url.password) throw new Rejected();
    const headers: Record<string, string> = { Accept: 'application/json' };
    if (this.cookies.size) headers.Cookie = Array.from(this.cookies, ([key, value]) => `${key}=${value}`).join('; ');
    const form = body instanceof URLSearchParams;
    if (body) headers['Content-Type'] = form ? 'application/x-www-form-urlencoded' : 'application/json';
    const result = await this.device
      .request(url.href, method, headers, body ? (form ? body.toString() : JSON.stringify(body)) : null)
      .catch(() => {
        throw new Offline();
      });
    for (const cookie of result.cookies) {
      const pair = cookie.split(';')[0];
      const index = pair.indexOf('=');
      if (index > 0) this.cookie(pair.slice(0, index), pair.slice(index + 1));
    }
    if (result.status >= 400) {
      const error = /^\s*\{/.test(result.body) ? parse(result.body) : {};
      throw new ApiError(result.status, error.code ?? error.error, error.data);
    }
    return result;
  }
  async api(path: string, method = 'GET', body?: object | URLSearchParams) {
    const result = await this.send(path, method, body);
    if (result.status >= 300) throw new Rejected();
    // Some Experience endpoints acknowledge creation with plain text.
    return /^\s*[[{]/.test(result.body) ? parse(result.body) : {};
  }
  async discovery() {
    const config = await this.api('/oidc/.well-known/openid-configuration');
    if (config.issuer !== `${logto}/oidc`) throw new Rejected();
    return config;
  }
  async authorize(method: Method, web: boolean) {
    const config = await this.discovery();
    const state = await this.device.random();
    const verifier = await this.device.random();
    const nonce = await this.device.random();
    const url = new URL(config.authorization_endpoint);
    if (url.origin !== logto) throw new Rejected();
    const params = new URLSearchParams({
      client_id: client,
      redirect_uri: redirect,
      response_type: 'code',
      prompt: 'consent',
      scope: 'openid profile offline_access email admin active',
      resource,
      state,
      nonce,
      code_challenge_method: 'S256',
      code_challenge: await this.device.challenge(verifier),
    });
    if (web && method !== 'email') params.set('direct_sign_in', `social:${method}`);
    url.search = params.toString();
    return { url: url.href, state, nonce, verifier, config };
  }
  async identity(token: string, config: { jwks_uri: string; issuer: string }, nonce?: string) {
    const parts = token.split('.');
    if (parts.length !== 3) throw new Rejected();
    const header = claims(parts[0]);
    if (header.alg !== 'ES384' || !header.kid) throw new Rejected();
    const { keys } = await this.api(config.jwks_uri);
    const key = keys.find(
      (key: { kid: string; kty: string; crv: string; alg: string }) =>
        key.kid === header.kid && key.kty === 'EC' && key.crv === 'P-384' && key.alg === 'ES384',
    );
    if (!key) throw new Rejected();
    const point = new Uint8Array([4, ...decode(key.x), ...decode(key.y)]);
    const message = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
    if (!p384.verify(decode(parts[2]), message, point, { lowS: false })) throw new Rejected();
    const id = claims(parts[1]);
    if (
      id.iss !== config.issuer ||
      id.aud !== client ||
      !id.sub ||
      typeof id.sub !== 'string' ||
      typeof id.exp !== 'number' ||
      !(id.exp > Date.now() / 1000) ||
      (nonce && id.nonce !== nonce)
    )
      throw new Rejected();
    return id;
  }
}
