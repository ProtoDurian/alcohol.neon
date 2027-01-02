import { expect, test } from 'bun:test';
import { p384 } from '@noble/curves/nist.js';
import { callbackCode, client, type Device, logto, type Response, redirect, resource } from '../src/auth/logto';
import { Auth, type State } from '../src/auth/session';

const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString('base64url');
const { secretKey, publicKey } = p384.keygen();
const point = p384.Point.fromBytes(publicKey).toBytes(false);
const key = {
  kid: 'fake',
  kty: 'EC',
  crv: 'P-384',
  alg: 'ES384',
  x: Buffer.from(point.slice(1, 49)).toString('base64url'),
  y: Buffer.from(point.slice(49)).toString('base64url'),
};
const jwt = (payload: object) => {
  const input = [encode({ kid: 'fake', alg: 'ES384' }), encode(payload)].join('.');
  const signature = p384.sign(new TextEncoder().encode(input), secretKey);
  return `${input}.${Buffer.from(signature).toString('base64url')}`;
};
const response = (body: object, status = 200, location = '', cookies: string[] = []): Response => ({
  body: JSON.stringify(body),
  status,
  location,
  cookies,
});
const issuer = `${logto}/oidc`;
function fixture() {
  let saved: string | null = null;
  const states: State[] = [];
  const timings: unknown[] = [];
  const requests: string[] = [];
  const calls: Record<string, string>[] = [];
  let state = '';
  let nonce = '';
  const setup = { expired: false, offline: false, wrongNonce: false, wrongState: false, newUser: false, linked: false };
  const device: Device = {
    random: async () => crypto.randomUUID(),
    challenge: async () => 'challenge',
    google: async () => jwt({ sub: 'user', email_verified: true }),
    apple: async (_, state) => ({ token: jwt({ nonce: 'apple-nonce' }), state, code: 'apple-code' }),
    browser: async url => {
      const params = new URL(url).searchParams;
      state = params.get('state') ?? '';
      nonce = params.get('nonce') ?? '';
      expect(params.get('direct_sign_in')).toBe('social:google');
      return `${redirect}?code=code&state=${state}`;
    },
    async request(url, method, headers, body) {
      const { pathname, searchParams } = new URL(url);
      requests.push(pathname);
      if (pathname.endsWith('openid-configuration')) {
        if (setup.offline) throw new Error('offline');
        return response({
          issuer,
          authorization_endpoint: `${issuer}/auth`,
          token_endpoint: `${issuer}/token`,
          jwks_uri: `${issuer}/keys`,
          revocation_endpoint: `${issuer}/revoke`,
        });
      }
      if (pathname === '/oidc/auth') {
        state = searchParams.get('state') ?? '';
        nonce = searchParams.get('nonce') ?? '';
        expect(searchParams.get('resource')).toBe(resource);
        expect(searchParams.get('code_challenge_method')).toBe('S256');
        return response({}, 302, '/sign-in', ['interaction=fake; HttpOnly']);
      }
      if (pathname.startsWith('/api/experience')) {
        expect(headers.Cookie).toContain('interaction=fake');
        const data = JSON.parse(body ?? '{}');
        calls.push(data);
        if (pathname.endsWith('authorization-uri'))
          return response({
            verificationId: 'apple',
            authorizationUri: 'https://appleid.apple.com/?nonce=apple-nonce',
          });
        if (pathname.endsWith('verify') && data.connectorData?.credential)
          expect(headers.Cookie).toContain(`g_csrf_token=${data.connectorData.g_csrf_token}`);
        if (pathname.endsWith('identification') && setup.newUser && data.verificationId) {
          return calls.some(call => call.interactionEvent === 'Register')
            ? response({ code: 'user.missing_profile', data: { missingProfile: ['username'] } }, 400)
            : response({ code: 'user.user_not_exist' }, 404);
        }
        if (pathname.endsWith('identification') && setup.linked && !data.linkSocialIdentity)
          return response({ code: 'user.identity_not_exist', data: { relatedUser: {} } }, 404);
        if (pathname.endsWith('submit')) return response({ redirectTo: '/finish' });
        return response({ verificationId: 'verified' });
      }
      if (pathname === '/finish')
        return response({}, 302, `${redirect}?code=code&state=${setup.wrongState ? 'wrong' : state}`);
      if (pathname === '/oidc/token') {
        const form = new URLSearchParams(body ?? '');
        if (form.get('grant_type') === 'authorization_code')
          return response({
            id_token: jwt({
              iss: issuer,
              aud: client,
              nonce: setup.wrongNonce ? 'wrong' : nonce,
              sub: 'user',
              name: 'Ada',
              exp: Date.now() / 1000 + 600,
            }),
            refresh_token: 'first',
          });
        expect(form.get('resource')).toBe(resource);
        return setup.expired
          ? response({ error: 'invalid_grant' }, 400)
          : response({ refresh_token: 'rotated', access_token: 'access', expires_in: 600 });
      }
      if (pathname === '/oidc/keys') return response({ keys: [key] });
      if (pathname === '/oidc/revoke') expect(saved).toBeNull();
      if (pathname.endsWith('/Apple')) expect(method).toBe('PUT');
      return response({ principal: { username: 'Ada' } });
    },
  };
  const store = {
    read: async () => saved,
    save: async (value: string) => {
      saved = value;
    },
    clear: async () => {
      saved = null;
    },
  };
  const auth = new Auth(
    device,
    store,
    state => states.push(state),
    entry => timings.push(entry),
  );
  return { auth, device, states, requests, calls, timings, setup, store };
}
const ask = async () => 'sample';
test('Google signs in once, rotates its grant and clears storage before revocation', async () => {
  const { auth, states, store, requests, timings } = fixture();
  await auth.restore();
  await Promise.all([auth.signIn('google', ask), auth.signIn('google', ask)]);
  expect(states).toEqual([{ status: 'signedOut' }, { status: 'busy' }, { status: 'signedIn', name: 'Ada' }]);
  expect(timings).toEqual([{ method: 'google', ms: expect.any(Number) }]);
  expect(JSON.parse((await store.read()) ?? '{}').refresh).toBe('rotated');
  await auth.signOut();
  expect(states.at(-1)).toEqual({ status: 'signedOut' });
  expect(requests.at(-1)).toBe('/oidc/revoke');
});
test('cancellation quietly returns to the buttons', async () => {
  const { auth, device, states, store, timings } = fixture();
  device.google = async () => null;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)).toEqual({ status: 'signedOut' });
  expect(await store.read()).toBeNull();
  expect(timings).toHaveLength(0);
});
test('reject wrong state, lookalike callbacks and duplicate state', async () => {
  const { auth, setup, states, requests } = fixture();
  setup.wrongState = true;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(requests).not.toContain('/oidc/token');
  expect(() => callbackCode(`${redirect}X?code=c&state=s`, 's')).toThrow();
  expect(() => callbackCode(`${redirect}?code=c&state=s&state=s`, 's')).toThrow();
});
test('reject wrong Apple nonce before verification and wrong Logto nonce before storage', async () => {
  const { auth, device, states, requests, setup, store } = fixture();
  device.apple = async (_, state) => ({ token: jwt({ nonce: 'wrong' }), state, code: 'code' });
  await auth.restore();
  await auth.signIn('apple', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(requests.some(path => path.endsWith('/verify'))).toBe(false);
  setup.wrongNonce = true;
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(await store.read()).toBeNull();
});
test('offline restore keeps the session, expired grant clears it', async () => {
  const { auth, store, states, setup } = fixture();
  await store.save(JSON.stringify({ idToken: jwt({ sub: 'user' }), refresh: 'old', expires: 0 }));
  setup.offline = true;
  await auth.restore();
  expect(states.at(-1)?.status).toBe('retry');
  expect(await store.read()).toBeTruthy();
  setup.offline = false;
  setup.expired = true;
  await auth.restore();
  expect(states.at(-1)?.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});
test('Apple sends the one-use code to zinc and links a related account', async () => {
  const { auth, requests, setup, calls, store } = fixture();
  setup.linked = true;
  await auth.restore();
  await auth.signIn('apple', ask);
  expect(requests).toContain('/api/v1.0/User/Me/Apple');
  expect(calls.some(call => call.linkSocialIdentity)).toBe(true);
  expect(await store.read()).not.toContain('apple-code');
});
test('email registration asks for a valid username', async () => {
  const { auth, setup, states, calls } = fixture();
  setup.newUser = true;
  const answers = ['test@example.invalid', '123456', '1bad', 'Ada_2'];
  await auth.restore();
  await auth.signIn('email', async () => answers.shift() ?? '');
  expect(calls).toContainEqual({ type: 'username', value: 'Ada_2' });
  expect(states.at(-1)?.status).toBe('signedIn');
});
test('web fallback uses direct sign-in when Google native is unavailable', async () => {
  const { auth, device, states } = fixture();
  device.google = undefined;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('a refresh that finishes after sign-out cannot restore the session', async () => {
  const { auth, device, states, store } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  const current = JSON.parse((await store.read()) ?? '{}');
  await store.save(JSON.stringify({ ...current, expires: 0 }));
  const request = device.request;
  const started = Promise.withResolvers<void>();
  const resume = Promise.withResolvers<void>();
  device.request = async (url, method, headers, body) => {
    if (url.endsWith('/token')) {
      started.resolve();
      await resume.promise;
    }
    return request(url, method, headers, body);
  };
  const refreshing = auth.restore();
  await started.promise;
  await auth.signOut();
  expect(await store.read()).toBeNull();
  resume.resolve();
  await refreshing;
  expect(states.at(-1)?.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});

test('reject a tampered ID token before persisting anything', async () => {
  const { auth, device, states, store } = fixture();
  const request = device.request;
  device.request = async (url, method, headers, body) => {
    const result = await request(url, method, headers, body);
    if (!url.endsWith('/token')) return result;
    const data = JSON.parse(result.body);
    const [header, , signature] = data.id_token.split('.');
    data.id_token = [header, encode({ name: 'Changed' }), signature].join('.');
    return response(data);
  };
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(await store.read()).toBeNull();
});
